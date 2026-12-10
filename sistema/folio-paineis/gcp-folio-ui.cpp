// Omarchy Tweaks: carrega versões ajustadas de arquivos QML do Folio.
// O Folio cria a janela e os painéis com QQmlComponent(engine, qrc:/FolioUI/X.qml).
// Esta biblioteca, carregada por LD_PRELOAD pelo lançador gcp-folio, troca essa
// URL por $GCP_FOLIO_UI_DIR/X.qml quando o arquivo existe; senão, nada muda.
// Compilar:
//   g++ -shared -fPIC -O2 -Wl,--version-script=gcp-folio-ui.map
//     -o libgcp-folio-ui.so gcp-folio-ui.cpp $(pkg-config --cflags --libs Qt6Qml) -ldl
#include <QQmlComponent>
#include <QFileInfo>
#include <QUrl>
#include <QRegularExpression>
#include <QStringList>
#include <qqml.h>
#include "gcp-folio-tags.h"
#include "gcp-folio-files.h"
#include "gcp-folio-recursos.h"
#include <dlfcn.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>

namespace {
QString g_dir;
bool g_debug = false;
QtMessageHandler g_previous = nullptr;

// GCP_FOLIO_UI_LOG=arquivo: grava avisos do QML (o Folio fecha o stderr).
void logMessage(QtMsgType type, const QMessageLogContext &context, const QString &message)
{
    static const QByteArray path = qgetenv("GCP_FOLIO_UI_LOG");
    if (FILE *f = fopen(path.constData(), "a")) {
        fprintf(f, "%d %s\n", int(type), qPrintable(message));
        fclose(f);
    }
    if (g_previous)
        g_previous(type, context, message);
}

QUrl mapUrl(const QUrl &url)
{
    if (g_dir.isEmpty() || url.scheme() != QLatin1String("qrc"))
        return url;
    const QString path = url.path();
    if (!path.startsWith(QLatin1String("/FolioUI/")))
        return url;
    const QString local = g_dir + path.mid(8);  // mantém a barra
    if (!QFileInfo::exists(local))
        return url;
    if (g_debug)
        fprintf(stderr, "gcp-folio-ui: %s -> %s\n", qPrintable(url.toString()), qPrintable(local));
    static const bool logging = [] {
        if (!qEnvironmentVariableIsEmpty("GCP_FOLIO_UI_LOG"))
            g_previous = qInstallMessageHandler(logMessage);
        return true;
    }();
    Q_UNUSED(logging);
    static const int tags = qmlRegisterSingletonType<GcpFolioTags>(
        "GcpFolio", 1, 0, "Tags", [](QQmlEngine *, QJSEngine *) -> QObject * { return new GcpFolioTags; });
    Q_UNUSED(tags);
    static const int files = qmlRegisterSingletonType<GcpFolioFiles>(
        "GcpFolio", 1, 0, "FilesLocal", [](QQmlEngine *, QJSEngine *) -> QObject * { return new GcpFolioFiles; });
    static const int order = qmlRegisterType<GcpFolioOrder>("GcpFolio", 1, 0, "FolderOrder");
    static const int recursos = qmlRegisterSingletonType<GcpFolioRecursos>(
        "GcpFolio", 1, 0, "Recursos", [](QQmlEngine *, QJSEngine *) -> QObject * { return new GcpFolioRecursos; });
    Q_UNUSED(recursos);
    Q_UNUSED(files);
    Q_UNUSED(order);
    return QUrl::fromLocalFile(local);
}

__attribute__((constructor)) void gcp_init()
{
    // Os programas abertos pelo Folio não herdam a biblioteca nem o diretório.
    if (const char *pre = std::getenv("LD_PRELOAD"); pre && std::strstr(pre, "libgcp-folio-ui")) {
        QStringList keep;
        for (const QString &lib : QString::fromLocal8Bit(pre).split(QRegularExpression(QStringLiteral("[: ]")), Qt::SkipEmptyParts))
            if (!lib.contains(QLatin1String("libgcp-folio-ui")))
                keep << lib;
        if (keep.isEmpty())
            unsetenv("LD_PRELOAD");
        else
            setenv("LD_PRELOAD", qPrintable(keep.join(QLatin1Char(':'))), 1);
    }
    if (const char *dir = std::getenv("GCP_FOLIO_UI_DIR"); dir && *dir)
        g_dir = QString::fromLocal8Bit(dir);
    unsetenv("GCP_FOLIO_UI_DIR");
    g_debug = std::getenv("GCP_FOLIO_UI_DEBUG") != nullptr;
}
}

template <typename Fn>
Fn realSymbol(const char *name)
{
    void *sym = dlvsym(RTLD_NEXT, name, "Qt_6");
    if (!sym)
        sym = dlsym(RTLD_NEXT, name);
    return reinterpret_cast<Fn>(sym);
}

// Um arquivo ajustado com erro não pode deixar o Folio sem janela: marca o
// diretório como falho (o lançador deixa de usá-lo) e carrega o original.
bool failed(void *self, const QUrl &mapped, const QUrl &url)
{
    if (mapped == url)
        return false;
    auto *component = static_cast<QQmlComponent *>(self);
    if (!component->isError())
        return false;
    fprintf(stderr, "gcp-folio-ui: %s falhou, usando o original:\n%s\n",
            qPrintable(mapped.toLocalFile()), qPrintable(component->errorString()));
    if (FILE *f = fopen(qPrintable(g_dir + QStringLiteral("/.falhou")), "w"))
        fclose(f);
    g_dir.clear();
    component->~QQmlComponent();
    return true;
}

// QQmlComponent(QQmlEngine*, const QUrl&, QObject*): janelas e painéis.
extern "C" void _ZN13QQmlComponentC1EP10QQmlEngineRK4QUrlP7QObject(void *self, QQmlEngine *engine,
                                                                   const QUrl &url, QObject *parent)
{
    using Fn = void (*)(void *, QQmlEngine *, const QUrl &, QObject *);
    static Fn real = realSymbol<Fn>("_ZN13QQmlComponentC1EP10QQmlEngineRK4QUrlP7QObject");
    const QUrl mapped = mapUrl(url);
    real(self, engine, mapped, parent);
    if (failed(self, mapped, url))
        real(self, engine, url, parent);
}

// QQmlComponent(QQmlEngine*, const QUrl&, CompilationMode, QObject*): Loader.
extern "C" void _ZN13QQmlComponentC1EP10QQmlEngineRK4QUrlNS_15CompilationModeEP7QObject(
    void *self, QQmlEngine *engine, const QUrl &url, int mode, QObject *parent)
{
    using Fn = void (*)(void *, QQmlEngine *, const QUrl &, int, QObject *);
    static Fn real = realSymbol<Fn>("_ZN13QQmlComponentC1EP10QQmlEngineRK4QUrlNS_15CompilationModeEP7QObject");
    const QUrl mapped = mapUrl(url);
    real(self, engine, mapped, mode, parent);
    if (failed(self, mapped, url))
        real(self, engine, url, mode, parent);
}
