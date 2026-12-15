#pragma once

// Omarchy Tweaks: recursos do plugin "Omarchy Tweaks" no Folio.
//
// O plugin grava ${XDG_STATE_HOME}/omarchy-tweaks/efetivo.json com o
// estado de cada recurso já combinado com o estado do plugin (desabilitado ou
// removido = tudo desligado). Sem o arquivo, tudo fica ligado, como antes do
// plugin existir. As preferências do próprio Folio (ocultar extensões) ficam em
// folio.json, na mesma pasta. As duas leituras acompanham mudanças ao vivo.

#include <QClipboard>
#include <QDir>
#include <QDirIterator>
#include <QHash>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>
#include <unistd.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/time.h>
#include <thread>
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QPointer>
#include <QTimer>
#include <QVariantList>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QSaveFile>
#include <QDateTime>
#include <QUrl>
#include <QVariantMap>

class GcpFolioRecursos : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap estado READ estado NOTIFY changed)
    Q_PROPERTY(bool ocultarExtensoes READ ocultarExtensoes WRITE setOcultarExtensoes NOTIFY changed)
    // Muda a cada alteração de ícones de pasta: as ligações QML leem
    // (Recursos.iconesRev, Recursos.icone(caminho)) para se refazer.
    Q_PROPERTY(int iconesRev READ iconesRev NOTIFY iconesChanged)
    // Muda quando chega o estado de sincronização do GCP-Drive de alguma pasta:
    // (Recursos.driveRev, Recursos.estadoDrive(caminho)).
    Q_PROPERTY(int driveRev READ driveRev NOTIFY driveChanged)

public:
    explicit GcpFolioRecursos(QObject *parent = nullptr) : QObject(parent)
    {
        if (QDir().mkpath(directory))
            watcher.addPath(directory);
        connect(&watcher, &QFileSystemWatcher::directoryChanged, this, &GcpFolioRecursos::refresh);
        refresh();
        // Pastas do Drive vistas há pouco: o estado é pedido de novo a cada 3 s.
        driveTimer.setInterval(3000);
        connect(&driveTimer, &QTimer::timeout, this, [this] {
            bool any = false;
            for (auto it = drive.begin(); it != drive.end();) {
                if (it->seen.isValid() && it->seen.elapsed() > 15000) {
                    it = drive.erase(it);
                    continue;
                }
                any = true;
                if (!it->pending)
                    pedirDrive(it.key());
                ++it;
            }
            if (!any)
                driveTimer.stop();
        });
        clock.start();
    }

    QVariantMap estado() const { return flags; }
    int driveRev() const { return driveRevision; }

    // O sistema de arquivos de um caminho, pela montagem mais longa que o
    // contém em /proc/self/mountinfo (mais confiável que statfs em FUSE).
    static QString tipoMontagem(const QString &path)
    {
        QFileInfo info(path);
        QString real = info.exists() ? info.canonicalFilePath() : QFileInfo(info.absolutePath()).canonicalFilePath();
        if (real.isEmpty())
            real = QDir::cleanPath(info.absoluteFilePath());
        QFile file(QStringLiteral("/proc/self/mountinfo"));
        if (!file.open(QIODevice::ReadOnly))
            return {};
        QString best, type;
        const auto lines = file.readAll().split('\n');
        for (const QByteArray &line : lines) {
            const QList<QByteArray> fields = line.split(' ');
            const int dash = fields.indexOf("-");
            if (fields.size() < 5 || dash < 0 || dash + 1 >= fields.size())
                continue;
            QByteArray raw = fields[4], point;
            for (int i = 0; i < raw.size(); ++i) {
                if (raw[i] == '\\' && i + 3 < raw.size()) {
                    point.append(char(raw.mid(i + 1, 3).toInt(nullptr, 8)));
                    i += 3;
                } else {
                    point.append(raw[i]);
                }
            }
            const QString mount = QString::fromUtf8(point);
            const bool inside = mount == "/" || real == mount || real.startsWith(mount + "/");
            if (inside && mount.size() >= best.size()) {
                best = mount;
                type = QString::fromUtf8(fields[dash + 1]);
            }
        }
        return type;
    }

    // Está numa unidade do GCP-Drive (FUSE fuse.opengdrive)?
    Q_INVOKABLE bool noDrive(const QVariantList &paths) const
    {
        for (const QVariant &value : paths)
            if (value.toString().startsWith('/') && tipoMontagem(value.toString()) == QLatin1String("fuse.opengdrive"))
                return true;
        return false;
    }

    // Estado de sincronização de um item do GCP-Drive: "cloud", "local",
    // "offline", "sync" ou "" (fora do Drive / ainda sem resposta).
    Q_INVOKABLE QString estadoDrive(const QString &path)
    {
        if (!ativo(QStringLiteral("drive-sincronizacao")) || !path.startsWith('/'))
            return {};
        const QString folder = QFileInfo(path).absolutePath();
        auto it = drive.find(folder);
        if (it == drive.end()) {
            auto known = driveMounts.constFind(folder);
            const bool isDrive = known != driveMounts.constEnd() ? *known
                                 : (driveMounts.insert(folder, tipoMontagem(folder) == QLatin1String("fuse.opengdrive")).value());
            if (!isDrive)
                return {};
            it = drive.insert(folder, {});
            pedirDrive(folder);
            if (!driveTimer.isActive())
                driveTimer.start();
        }
        it->seen.start();
        return it->states.value(QFileInfo(path).fileName());
    }

    // O emblema instalado pelo GCP-Drive para um estado (SVG), ou "".
    Q_INVOKABLE QString emblemaDrive(const QString &state) const
    {
        if (state.isEmpty())
            return {};
        const QString name = "/icons/hicolor/scalable/apps/gcp-drive-emblem-" + state + ".svg";
        QStringList dirs = QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation);
        dirs << QStringLiteral("/usr/share") << QStringLiteral("/usr/local/share");
        for (const QString &dir : dirs)
            if (QFileInfo::exists(dir + name))
                return QUrl::fromLocalFile(dir + name).toString();
        return {};
    }

    Q_INVOKABLE bool ativo(const QString &key) const
    {
        const auto value = flags.value(key);
        return !value.isValid() || value.toBool();
    }

    bool ocultarExtensoes() const { return ativo(QStringLiteral("ocultar-extensoes")) && hide; }

    void setOcultarExtensoes(bool on)
    {
        if (on == hide)
            return;
        QJsonObject prefs = readJson(prefsFile);
        prefs.insert(QStringLiteral("ocultarExtensoes"), on);
        QSaveFile file(prefsFile);
        const auto bytes = QJsonDocument(prefs).toJson(QJsonDocument::Compact);
        if (file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size())
            file.commit();
        refresh();
    }

    // O nome mostrado na tela, sem a extensão quando o usuário pediu. Pastas,
    // arquivos ocultos (.bashrc) e nomes sem ponto ficam como estão.
    Q_INVOKABLE QString semExtensao(const QString &name, bool isDir) const
    {
        if (isDir || !ocultarExtensoes())
            return name;
        const int dot = name.lastIndexOf(QLatin1Char('.'));
        return dot > 0 && dot < name.size() - 1 ? name.left(dot) : name;
    }

    Q_INVOKABLE void copiarTexto(const QString &text) const
    {
        if (auto *clipboard = QGuiApplication::clipboard())
            clipboard->setText(text);
    }

    int iconesRev() const { return iconsRevision; }

    // Ícone escolhido para a pasta (caminho de um SVG simbólico) ou "".
    Q_INVOKABLE QString icone(const QString &path) const
    {
        if (!ativo(QStringLiteral("icones-pastas")))
            return {};
        const QString svg = icons.value(path);
        return svg.isEmpty() || !QFileInfo::exists(svg) ? QString() : svg;
    }

    // svg vazio volta ao ícone padrão.
    Q_INVOKABLE bool definirIcone(const QStringList &paths, const QString &svg)
    {
        if (!svg.isEmpty() && (!svg.endsWith(QLatin1String(".svg")) || !QFileInfo(svg).isFile()))
            return false;
        QJsonObject object = readJson(iconsFile, 4 << 20);
        for (const QString &path : paths) {
            if (!path.startsWith(QLatin1Char('/')))
                continue;
            if (svg.isEmpty())
                object.remove(path);
            else
                object.insert(path, svg);
        }
        QSaveFile file(iconsFile);
        const auto bytes = QJsonDocument(object).toJson(QJsonDocument::Indented);
        if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit())
            return false;
        refreshIcons();
        return true;
    }

    // Ícones simbólicos (monocromáticos) dos temas instalados, que o Glyph do
    // Folio desenha na cor do tema. Um por nome, preferindo o tema ativo do
    // GTK, depois Adwaita. [{nome, caminho, grupo}]
    Q_INVOKABLE QVariantList iconesSistema() const
    {
        if (!systemIcons.isEmpty())
            return systemIcons;
        QStringList roots;
        roots << QDir::homePath() + "/.local/share/icons" << QDir::homePath() + "/.icons";
        for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation))
            roots << dir + "/icons";
        roots.removeDuplicates();
        const QStringList preferred = {QStringLiteral("Adwaita"), QStringLiteral("breeze"), QStringLiteral("breeze-dark")};
        QHash<QString, QVariantMap> byName;
        QHash<QString, int> rank;
        for (const QString &root : roots) {
            const QStringList themes = QDir(root).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
            for (const QString &theme : themes) {
                const int themeRank = preferred.contains(theme) ? preferred.indexOf(theme) : preferred.size();
                QDirIterator it(root + "/" + theme, {QStringLiteral("*-symbolic.svg")}, QDir::Files, QDirIterator::Subdirectories);
                while (it.hasNext()) {
                    const QString file = it.next();
                    const QFileInfo info(file);
                    if (info.size() > 65536)
                        continue;
                    QString name = info.fileName();
                    name.chop(int(sizeof("-symbolic.svg")) - 1);
                    if (byName.contains(name) && rank.value(name) <= themeRank)
                        continue;
                    QString group = info.dir().dirName();
                    if (group.contains(QLatin1Char('x')) || group.at(0).isDigit())
                        group = QDir(info.dir().path() + "/..").canonicalPath().section(QLatin1Char('/'), -1);
                    byName.insert(name, {{QStringLiteral("nome"), name}, {QStringLiteral("caminho"), file},
                                         {QStringLiteral("grupo"), group}});
                    rank.insert(name, themeRank);
                }
            }
        }
        QStringList names = byName.keys();
        names.sort(Qt::CaseInsensitive);
        for (const QString &name : names)
            systemIcons.append(byName.value(name));
        return systemIcons;
    }

    // Ícone de uma ação rápida (plugin omarchy-tweaks-acoes do Folio, gerado
    // pelo Omarchy Tweaks a partir dos menus de serviço do Dolphin, ações do
    // Nemo e de outros gerenciadores). URL do arquivo, ou "" sem ícone.
    Q_INVOKABLE QString iconeAcao(const QString &plugin, const QString &id) const
    {
        if (plugin != QLatin1String("omarchy-tweaks-acoes") || !ativo(QStringLiteral("acoes-rapidas")))
            return {};
        const QString data = qEnvironmentVariable("XDG_DATA_HOME");
        const QString file = (QDir::isAbsolutePath(data) ? data : QDir::homePath() + "/.local/share")
                             + "/folio/plugins/omarchy-tweaks-acoes/icones.json";
        const QFileInfo info(file);
        const qint64 stamp = info.exists() ? info.lastModified().toMSecsSinceEpoch() ^ info.size() : -1;
        if (stamp != actionIconsStamp) {
            actionIconsStamp = stamp;
            actionIcons.clear();
            const auto object = readJson(file, 1 << 20);
            for (auto it = object.begin(); it != object.end(); ++it)
                if (it.value().isString())
                    actionIcons.insert(it.key(), it.value().toString());
        }
        const QString path = actionIcons.value(id);
        if (path.isEmpty() || !QFileInfo(path).isFile())
            return {};
        return QUrl::fromLocalFile(path).toString();
    }

    // Aplicativo de uma ação rápida (o submenu em que ela aparece), ou "" para
    // a ação ficar direto no menu. Vem de grupos.json, ao lado de icones.json.
    Q_INVOKABLE QString grupoAcao(const QString &plugin, const QString &id) const
    {
        if (plugin != QLatin1String("omarchy-tweaks-acoes") || !ativo(QStringLiteral("acoes-rapidas")))
            return {};
        const QString data = qEnvironmentVariable("XDG_DATA_HOME");
        const QString file = (QDir::isAbsolutePath(data) ? data : QDir::homePath() + "/.local/share")
                             + "/folio/plugins/omarchy-tweaks-acoes/grupos.json";
        const QFileInfo info(file);
        const qint64 stamp = info.exists() ? info.lastModified().toMSecsSinceEpoch() ^ info.size() : -1;
        if (stamp != actionGroupsStamp) {
            actionGroupsStamp = stamp;
            actionGroups.clear();
            const auto object = readJson(file, 1 << 20);
            for (auto it = object.begin(); it != object.end(); ++it)
                if (it.value().isString())
                    actionGroups.insert(it.key(), it.value().toString());
        }
        return actionGroups.value(id);
    }

    // Itens em drives montados (nuvem montada em FUSE, rede) e em
    // discos sem lixeira gravável não podem ir para a lixeira: o Folio
    // mostrava "Não foi possível mover para a lixeira". Esses vão direto para
    // a exclusão permanente, sempre depois de perguntar.
    Q_INVOKABLE bool semLixeira(const QVariantList &paths) const
    {
        const QStorageInfo home(QDir::homePath());
        for (const QVariant &value : paths) {
            const QString path = value.toString();
            if (!path.startsWith('/'))
                continue;
            const QFileInfo info(path);
            QStorageInfo storage(info.isSymLink() ? info.absolutePath() : path);
            QString type = tipoMontagem(info.isSymLink() ? info.absolutePath() : path);
            if (type.isEmpty() && storage.isValid())
                type = QString::fromLatin1(storage.fileSystemType());
            if (type.startsWith("fuse.") && type != "fuse.gocryptfs")
                return true;
            if (!storage.isValid())
                continue;
            if (type.startsWith("fuse.") && type != "fuse.gocryptfs")
                return true;
            static const QStringList remote = {"nfs", "nfs4", "cifs", "smb3", "sshfs", "9p", "davfs"};
            if (remote.contains(type))
                return true;
            if (storage.rootPath() == home.rootPath())
                continue;
            // Outro disco: a lixeira fica em <raiz>/.Trash-<uid>.
            const QString trash = storage.rootPath() + "/.Trash-" + QString::number(getuid());
            if (!QFileInfo(trash).isDir() && !QFileInfo(storage.rootPath()).isWritable())
                return true;
        }
        return false;
    }

    // Abre a pasta numa janela nova do Files (aba solta para fora).
    Q_INVOKABLE bool novaJanela(const QString &path) const
    {
        if (!QFileInfo(path).isDir())
            return false;
        const QString config = qEnvironmentVariable("XDG_CONFIG_HOME");
        const QString launcher = (QDir::isAbsolutePath(config) ? config : QDir::homePath() + "/.config")
                                 + "/omarchy/gcp-folio/bin/folio";
        const QString program = QFileInfo(launcher).isExecutable() ? launcher : QStringLiteral("folio");
        return QProcess::startDetached(program, {path});
    }

signals:
    void changed();
    void iconesChanged();
    void driveChanged();

private:
    struct DriveFolder {
        QHash<QString, QString> states;
        QElapsedTimer seen;
        bool pending = false;
    };

    static QString driveSocket()
    {
        const QString custom = qEnvironmentVariable("GCP_DRIVE_SOCKET");
        if (QDir::isAbsolutePath(custom))
            return custom;
        const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
        if (QDir::isAbsolutePath(runtime) && QFileInfo::exists(runtime + "/gcp-drive.sock"))
            return runtime + "/gcp-drive.sock";
        const QString data = qEnvironmentVariable("XDG_DATA_HOME");
        return (QDir::isAbsolutePath(data) ? data : QDir::homePath() + "/.local/share") + "/opengdrive/control.sock";
    }

    // Pergunta ao GCP-Drive, fora da linha da interface, o estado dos itens
    // de uma pasta: {"Args":["states",pasta]} → {"Out":"{nome: estado}"}.
    void pedirDrive(const QString &folder)
    {
        auto it = drive.find(folder);
        if (it == drive.end())
            return;
        it->pending = true;
        const QByteArray socketPath = QFile::encodeName(driveSocket());
        const QByteArray request = QJsonDocument(QJsonObject{{QStringLiteral("Args"), QJsonArray{QStringLiteral("states"), folder}}})
                                       .toJson(QJsonDocument::Compact) + '\n';
        QPointer<GcpFolioRecursos> self(this);
        std::thread([self, folder, socketPath, request] {
            QByteArray reply;
            const int fd = ::socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
            sockaddr_un addr{};
            addr.sun_family = AF_UNIX;
            if (fd >= 0 && socketPath.size() < int(sizeof(addr.sun_path))) {
                memcpy(addr.sun_path, socketPath.constData(), socketPath.size());
                timeval tv{1, 0};
                setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
                setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
                if (::connect(fd, reinterpret_cast<sockaddr *>(&addr), sizeof addr) == 0
                    && ::send(fd, request.constData(), request.size(), MSG_NOSIGNAL) == request.size()) {
                    char buffer[8192];
                    ssize_t n;
                    while (reply.size() < (4 << 20) && !reply.contains('\n') && (n = ::recv(fd, buffer, sizeof buffer, 0)) > 0)
                        reply.append(buffer, n);
                }
            }
            if (fd >= 0)
                ::close(fd);
            QMetaObject::invokeMethod(qApp, [self, folder, reply] {
                if (self)
                    self->receberDrive(folder, reply);
            }, Qt::QueuedConnection);
        }).detach();
    }

    void receberDrive(const QString &folder, const QByteArray &reply)
    {
        auto it = drive.find(folder);
        if (it == drive.end())
            return;
        it->pending = false;
        QHash<QString, QString> next;
        const QJsonObject answer = QJsonDocument::fromJson(reply.trimmed()).object();
        const QJsonObject states = QJsonDocument::fromJson(answer.value(QStringLiteral("Out")).toString().toUtf8()).object();
        static const QStringList known = {"cloud", "local", "offline", "sync"};
        for (auto s = states.begin(); s != states.end(); ++s)
            if (known.contains(s.value().toString()))
                next.insert(s.key(), s.value().toString());
        if (next != it->states) {
            it->states = next;
            ++driveRevision;
            emit driveChanged();
        }
    }

    static QString stateDirectory()
    {
        const QString state = qEnvironmentVariable("XDG_STATE_HOME");
        return (QDir::isAbsolutePath(state) ? state : QDir::homePath() + "/.local/state") + "/omarchy-tweaks";
    }

    static QJsonObject readJson(const QString &filename, qint64 limit = 65536)
    {
        QFile file(filename);
        if (!file.open(QIODevice::ReadOnly) || file.size() > limit)
            return {};
        const auto document = QJsonDocument::fromJson(file.readAll());
        return document.isObject() ? document.object() : QJsonObject();
    }

    void refresh()
    {
        QVariantMap next;
        const auto object = readJson(stateFile);
        for (auto it = object.begin(); it != object.end(); ++it)
            if (it.value().isBool())
                next.insert(it.key(), it.value().toBool());
        const bool nextHide = readJson(prefsFile).value(QStringLiteral("ocultarExtensoes")).toBool(false);
        if (next != flags || nextHide != hide) {
            flags = next;
            hide = nextHide;
            emit changed();
            ++iconsRevision;
            emit iconesChanged();
        }
        refreshIcons();
    }

    void refreshIcons()
    {
        QHash<QString, QString> next;
        const auto object = readJson(iconsFile, 4 << 20);
        for (auto it = object.begin(); it != object.end(); ++it)
            if (it.value().isString())
                next.insert(it.key(), it.value().toString());
        if (next != icons) {
            icons = next;
            ++iconsRevision;
            emit iconesChanged();
        }
    }

    const QString directory = stateDirectory();
    const QString stateFile = directory + "/efetivo.json";
    const QString prefsFile = directory + "/folio.json";
    const QString iconsFile = directory + "/folio-icones.json";
    QHash<QString, QString> icons;
    int iconsRevision = 0;
    mutable QVariantList systemIcons;
    mutable QHash<QString, QString> actionIcons;
    mutable qint64 actionIconsStamp = -2;
    mutable QHash<QString, QString> actionGroups;
    mutable qint64 actionGroupsStamp = -2;
    QHash<QString, DriveFolder> drive;
    QHash<QString, bool> driveMounts;
    QTimer driveTimer;
    QElapsedTimer clock;
    int driveRevision = 0;
    QFileSystemWatcher watcher;
    QVariantMap flags;
    bool hide = false;
};
