#pragma once

#include <QCollator>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QHash>
#include <QSaveFile>
#include <QSortFilterProxyModel>
#include <QStringList>
#include <QFileSystemWatcher>
#include <QMetaProperty>
#include <QTimer>
#include <sys/stat.h>
#include <unistd.h>

class GcpFolioFiles : public QObject
{
    Q_OBJECT

public:
    using QObject::QObject;

    Q_INVOKABLE QString lastSaveFolder() const
    {
        QFile file(stateFile());
        if (!file.open(QIODevice::ReadOnly))
            return {};
        const QString folder = QString::fromUtf8(file.readAll());
        const QFileInfo info(folder);
        return QDir::isAbsolutePath(folder) && info.isDir() && info.isReadable() ? folder : QString();
    }

    Q_INVOKABLE void rememberSave(const QString &path) const
    {
        if (!QDir::isAbsolutePath(path))
            return;
        const QString filename = stateFile();
        if (!QDir().mkpath(QFileInfo(filename).absolutePath()))
            return;
        QSaveFile file(filename);
        if (file.open(QIODevice::WriteOnly)) {
            const auto folder = QFileInfo(path).absolutePath().toUtf8();
            if (file.write(folder) == folder.size())
                file.commit();
        }
    }

    Q_INVOKABLE QDateTime created(const QString &path) const
    {
        return QDir::isAbsolutePath(path) ? QFileInfo(path).birthTime() : QDateTime();
    }

    // Permissões no formato octal do Unix (0644...), -1 se ilegível.
    Q_INVOKABLE int mode(const QString &path) const
    {
        struct stat info {};
        if (!QDir::isAbsolutePath(path) || lstat(QFile::encodeName(path).constData(), &info) != 0)
            return -1;
        return int(info.st_mode & 07777);
    }

    // "rwx r-x r--", como no terminal, para a coluna Permissões.
    Q_INVOKABLE QString modeText(const QString &path) const
    {
        const int m = mode(path);
        if (m < 0)
            return QStringLiteral("—");
        QString text;
        for (int shift = 6; shift >= 0; shift -= 3) {
            text += (m >> shift & 4) ? QLatin1Char('r') : QLatin1Char('-');
            text += (m >> shift & 2) ? QLatin1Char('w') : QLatin1Char('-');
            text += (m >> shift & 1) ? QLatin1Char('x') : QLatin1Char('-');
            if (shift)
                text += QLatin1Char(' ');
        }
        return text;
    }

    Q_INVOKABLE bool isDir(const QString &path) const
    {
        return QDir::isAbsolutePath(path) && QFileInfo(path).isDir();
    }

    Q_INVOKABLE QString owner(const QString &path) const
    {
        return QDir::isAbsolutePath(path) ? QFileInfo(path).owner() : QString();
    }

    Q_INVOKABLE QString group(const QString &path) const
    {
        return QDir::isAbsolutePath(path) ? QFileInfo(path).group() : QString();
    }

    Q_INVOKABLE bool canChangeMode(const QString &path) const
    {
        struct stat info {};
        return QDir::isAbsolutePath(path) && lstat(QFile::encodeName(path).constData(), &info) == 0
            && !S_ISLNK(info.st_mode) && info.st_uid == geteuid();
    }

    // Muda só os 9 bits rwx de itens do próprio usuário; links simbólicos
    // ficam de fora. Devolve quantos itens mudaram.
    Q_INVOKABLE int setMode(const QStringList &paths, int rwx) const
    {
        int changed = 0;
        for (const auto &path : paths) {
            if (!canChangeMode(path))
                continue;
            struct stat info {};
            if (lstat(QFile::encodeName(path).constData(), &info) != 0)
                continue;
            const mode_t next = (info.st_mode & 07000) | mode_t(rwx & 0777);
            if (chmod(QFile::encodeName(path).constData(), next) == 0)
                ++changed;
        }
        return changed;
    }

private:
    static QString stateFile()
    {
        const QString base = qEnvironmentVariable("XDG_STATE_HOME");
        return (base.isEmpty() ? QDir::homePath() + "/.local/state" : base)
            + "/omarchy-tweaks/folio-ultimo-destino";
    }
};

class GcpFolioOrder : public QSortFilterProxyModel
{
    Q_OBJECT

public:
    explicit GcpFolioOrder(QObject *parent = nullptr) : QSortFilterProxyModel(parent)
    {
        collator.setNumericMode(true);
        collator.setCaseSensitivity(Qt::CaseInsensitive);
        refresh.setSingleShot(true);
        refresh.setInterval(250);
        connect(&refresh, &QTimer::timeout, this, [this] {
            if (!key.isEmpty())
                emit stale();
            watchFolder();
        });
        // A pasta mudou no disco (arquivo salvo, baixado, renomeado): espera
        // o Folio atualizar a lista e reordena.
        connect(&folderWatch, &QFileSystemWatcher::directoryChanged, this, [this] {
            later.start();
        });
        later.setSingleShot(true);
        later.setInterval(600);
        connect(&later, &QTimer::timeout, this, [this] { touch(); });
    }

    Q_INVOKABLE int sourceRow(int row) const
    {
        return mapToSource(index(row, 0)).row();
    }

    Q_INVOKABLE int visualRow(int row) const
    {
        return mapFromSource(sourceModel()->index(row, 0)).row();
    }

    Q_INVOKABLE void orderBy(const QString &field, bool reverse, bool groupFolders)
    {
        key = field;
        descending = reverse;
        foldersFirst = groupFolders;
        dates.clear();
        if (sortColumn() == (key.isEmpty() ? -1 : 0))
            invalidate();
        else
            sort(key.isEmpty() ? -1 : 0);
    }

    void setSourceModel(QAbstractItemModel *model) override
    {
        for (const auto &connection : std::as_const(watching))
            disconnect(connection);
        watching.clear();
        roles.clear();
        dates.clear();
        if (model) {
            watching << connect(model, &QAbstractItemModel::modelAboutToBeReset, this, [this] { dates.clear(); });
            // Arquivo salvo, baixado, renomeado ou apagado com uma coluna de
            // ordenação ativa: nem todo aviso do Folio faz o Qt reordenar
            // (lote, reinício, papéis próprios). Pede uma nova ordenação, no
            // máximo a cada 250 ms. Avisos que não mexem na ordem (seleção,
            // expansão) ficam de fora, senão reordenar geraria outro aviso.
            const auto changed = [this] { touch(); };
            watching << connect(model, &QAbstractItemModel::dataChanged, this,
                                [this](const QModelIndex &, const QModelIndex &, const QList<int> &changedRoles) {
                if (changedRoles.isEmpty() || affectsOrder(changedRoles))
                    touch();
            });
            watching << connect(model, &QAbstractItemModel::rowsInserted, this, changed);
            watching << connect(model, &QAbstractItemModel::rowsRemoved, this, changed);
            watching << connect(model, &QAbstractItemModel::rowsMoved, this, changed);
            watching << connect(model, &QAbstractItemModel::modelReset, this, changed);
        }
        QSortFilterProxyModel::setSourceModel(model);
        watchFolder();
    }

signals:
    // A ordem atual ficou velha: a interface reordena guardando o cursor.
    void stale();

protected:
    bool lessThan(const QModelIndex &left, const QModelIndex &right) const override
    {
        // The native model flattens expanded folders. Compare branches at
        // their first different sibling, keeping parents above descendants.
        auto a = left;
        auto b = right;
        int depthA = value(a, "depth").toInt(), depthB = value(b, "depth").toInt();
        while (depthA > depthB) {
            a = parentOf(a);
            --depthA;
        }
        while (depthB > depthA) {
            b = parentOf(b);
            --depthB;
        }
        if (a == b)
            return left == a && left != right;
        while (depthA > 0) {
            const auto parentA = parentOf(a), parentB = parentOf(b);
            if (parentA == parentB || !parentA.isValid() || !parentB.isValid())
                break;
            a = parentA;
            b = parentB;
            --depthA;
        }
        if (!a.isValid() || !b.isValid())
            return left.row() < right.row();

        const bool folderA = value(a, "isDir").toBool(), folderB = value(b, "isDir").toBool();
        if (foldersFirst && folderA != folderB)
            return folderA;
        int comparison = 0;
        if (key == "created" || key == "modified") {
            const auto first = key == "created" ? birth(a) : value(a, "modified").toDateTime();
            const auto second = key == "created" ? birth(b) : value(b, "modified").toDateTime();
            if (first.isValid() != second.isValid())
                return first.isValid();
            comparison = compare(first, second);
        } else if (key == "size") {
            comparison = folderA != folderB ? (folderA ? -1 : 1)
                : folderA ? compare(value(a, "itemCount").toInt(), value(b, "itemCount").toInt())
                : compare(value(a, "size").toLongLong(), value(b, "size").toLongLong());
        } else if (key == "type") {
            comparison = collator.compare(type(a), type(b));
        } else if (key == "owner") {
            const auto first = QFileInfo(value(a, "path").toString()).owner();
            const auto second = QFileInfo(value(b, "path").toString()).owner();
            comparison = collator.compare(first, second);
        } else if (key == "perm") {
            struct stat first {}, second {};
            lstat(QFile::encodeName(value(a, "path").toString()).constData(), &first);
            lstat(QFile::encodeName(value(b, "path").toString()).constData(), &second);
            comparison = compare(int(first.st_mode & 0777), int(second.st_mode & 0777));
        } else if (key == "name") {
            comparison = collator.compare(value(a, "name").toString(), value(b, "name").toString());
        }
        return comparison == 0 ? a.row() < b.row() : descending ? comparison > 0 : comparison < 0;
    }

private:
    QString key;
    bool descending = false;
    bool foldersFirst = false;
    QCollator collator;
    QList<QMetaObject::Connection> watching;
    QTimer refresh;
    QTimer later;
    QFileSystemWatcher folderWatch;

    void touch()
    {
        dates.clear();
        if (!refresh.isActive())
            refresh.start();
    }

    bool affectsOrder(const QList<int> &changedRoles) const
    {
        static const QList<QByteArray> relevant = { "name", "modified", "size", "itemCount", "isDir",
                                                    "extension", "mime", "path", "depth" };
        const auto names = sourceModel()->roleNames();
        for (int role : changedRoles)
            if (role < Qt::UserRole || relevant.contains(names.value(role)))
                return true;
        return false;
    }

    // Vigia a pasta aberta (a propriedade "path" do modelo do Folio).
    void watchFolder()
    {
        const auto path = sourceModel() ? sourceModel()->property("path").toString() : QString();
        const auto watched = folderWatch.directories();
        if (watched.size() == 1 && watched.first() == path)
            return;
        if (!watched.isEmpty())
            folderWatch.removePaths(watched);
        if (QDir::isAbsolutePath(path) && QFileInfo(path).isDir())
            folderWatch.addPath(path);
    }
    mutable QHash<QString, QDateTime> dates;
    mutable QHash<QByteArray, int> roles;

    template <typename T>
    static int compare(const T &a, const T &b) { return a < b ? -1 : b < a ? 1 : 0; }

    QVariant value(const QModelIndex &index, const QByteArray &name) const
    {
        auto role = roles.constFind(name);
        if (role == roles.cend())
            role = roles.insert(name, sourceModel()->roleNames().key(name, -1));
        return index.data(role.value());
    }

    QModelIndex parentOf(const QModelIndex &index) const
    {
        int row = -1;
        QMetaObject::invokeMethod(sourceModel(), "parentRow", Q_RETURN_ARG(int, row), Q_ARG(int, index.row()));
        return sourceModel()->index(row, 0);
    }

    QDateTime birth(const QModelIndex &index) const
    {
        const auto path = value(index, "path").toString();
        auto date = dates.constFind(path);
        if (date == dates.cend())
            date = dates.insert(path, QDir::isAbsolutePath(path) ? QFileInfo(path).birthTime() : QDateTime());
        return date.value();
    }

    QString type(const QModelIndex &index) const
    {
        if (value(index, "isDir").toBool())
            return QStringLiteral("Pasta");
        const auto extension = value(index, "extension").toString();
        return extension.isEmpty() ? value(index, "mime").toString() : extension;
    }
};
