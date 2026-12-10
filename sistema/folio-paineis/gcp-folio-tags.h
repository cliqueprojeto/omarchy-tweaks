#pragma once

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QObject>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <fcntl.h>
#include <QVariant>
#include <sys/stat.h>

class GcpFolioTags : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList palette READ palette NOTIFY changed)
    Q_PROPERTY(QVariantList customColors READ customColors NOTIFY changed)
    Q_PROPERTY(int revision READ revision NOTIFY changed)

public:
    explicit GcpFolioTags(QObject *parent = nullptr) : QObject(parent)
    {
        if (QDir().mkpath(directory))
            watcher.addPath(directory);
        connect(&watcher, &QFileSystemWatcher::directoryChanged, this, &GcpFolioTags::refresh);
        refresh();
    }

    QVariantList palette() const
    {
        QVariantList result;
        for (const auto &tag : colors)
            result.append(QVariantMap{{"id", tag.id}, {"name", QString::fromUtf8(tag.name)}, {"color", tag.color}, {"custom", false}});
        return result + customColors();
    }

    // Cores criadas pelo usuário (menu de contexto ou plugin Explorador e
    // Janelas), em folio-cores.json: [{"id": "c-…", "name": "…", "color": "#rrggbb"}].
    QVariantList customColors() const
    {
        QVariantList result;
        for (const auto &value : custom) {
            const auto entry = value.toObject();
            result.append(QVariantMap{{"id", entry.value("id").toString()}, {"name", entry.value("name").toString()},
                                      {"color", entry.value("color").toString()}, {"custom", true}});
        }
        return result;
    }

    Q_INVOKABLE QString addColor(const QString &name, const QString &color)
    {
        static const QRegularExpression hex(QStringLiteral("^#[0-9a-fA-F]{6}$"));
        const QString label = name.trimmed().left(40);
        if (!hex.match(color).hasMatch() || label.isEmpty())
            return {};
        const QString id = QStringLiteral("c-%1").arg(QRandomGenerator::global()->generate() & 0xffffff, 6, 16, QLatin1Char('0'));
        const bool ok = writeCustom([&](QJsonArray &list) {
            if (list.size() < 48)
                list.append(QJsonObject{{"id", id}, {"name", label}, {"color", color.toLower()}});
        });
        return ok && !customColor(id).isEmpty() ? id : QString();
    }

    // Remove a cor e as etiquetas que a usavam.
    Q_INVOKABLE bool removeColor(const QString &id)
    {
        if (!id.startsWith(QLatin1String("c-")))
            return false;
        const bool ok = writeCustom([&](QJsonArray &list) {
            for (int i = list.size() - 1; i >= 0; --i)
                if (list.at(i).toObject().value("id").toString() == id)
                    list.removeAt(i);
        });
        return ok && update([&](QJsonObject &current) {
            const auto before = current;
            for (auto it = before.begin(); it != before.end(); ++it)
                if (it.value().toObject().value("tag").toString() == id)
                    current.remove(it.key());
        });
    }

    int revision() const { return generation; }

    Q_INVOKABLE QString tag(const QString &path) const
    {
        const auto entry = records.value(path).toObject();
        return matches(path, entry) ? entry.value("tag").toString() : QString();
    }

    Q_INVOKABLE QVariantList entries(const QString &id) const
    {
        QVariantList result;
        for (auto it = records.begin(); it != records.end(); ++it) {
            const auto entry = it.value().toObject();
            if (entry.value("tag").toString() != id || !matches(it.key(), entry))
                continue;
            const QFileInfo item(it.key());
            result.append(QVariantMap{{"path", it.key()}, {"name", item.fileName()},
                                      {"parent", item.path()}, {"folder", item.isDir()}});
        }
        return result;
    }

    Q_INVOKABLE bool assign(const QStringList &paths, const QString &id)
    {
        if (!id.isEmpty() && color(id).isEmpty())
            return false;
        QJsonObject items;
        for (const auto &path : paths) {
            if (!path.startsWith('/') || QDir::cleanPath(path) != path)
                return false;
            if (!id.isEmpty()) {
                const QString key = identity(path);
                if (key.isEmpty())
                    return false;
                items.insert(path, QJsonObject{{"tag", id}, {"identity", key}});
            }
        }
        return update([&](QJsonObject &current) {
            for (const auto &path : paths) {
                if (id.isEmpty())
                    current.remove(path);
                else
                    current.insert(path, items.value(path));
            }
        });
    }

    Q_INVOKABLE QString color(const QString &id) const
    {
        const auto *entry = colorFor(id);
        return entry ? QString::fromLatin1(entry->color) : customColor(id);
    }

    Q_INVOKABLE bool renamed(const QString &from, const QString &to)
    {
        if (from == to || !from.startsWith('/') || !to.startsWith('/'))
            return true;
        return update([&](QJsonObject &current) {
            const auto before = current;
            const QString prefix = from + '/';
            for (auto it = before.begin(); it != before.end(); ++it) {
                if (it.key() != from && !it.key().startsWith(prefix))
                    continue;
                const QString path = to + it.key().mid(from.size());
                if (matches(path, it.value().toObject())) {
                    current.remove(it.key());
                    current.insert(path, it.value());
                }
            }
        });
    }

signals:
    void changed();

private:
    struct Tag { const char *id; const char *name; const char *color; };
    static constexpr Tag colors[] = {
        {"red", "Vermelho", "#f26368"}, {"orange", "Laranja", "#ef9949"},
        {"yellow", "Amarelo", "#eac552"}, {"green", "Verde", "#59c68b"},
        {"blue", "Azul", "#65a9f5"}, {"purple", "Roxo", "#b68af5"},
        {"gray", "Cinza", "#9ba6b4"}
    };

    static const Tag *colorFor(const QString &id)
    {
        for (const auto &tag : colors)
            if (id == QLatin1String(tag.id))
                return &tag;
        return nullptr;
    }

    // O inode e a data de criação distinguem itens no mesmo caminho. No
    // Btrfs, o número de dispositivo de um subvolume pode mudar na montagem.
    // Sem data de criação, use o dispositivo como discriminador adicional.
    static QString identity(const QString &path)
    {
        struct statx info {};
        if (statx(AT_FDCWD, QFile::encodeName(path).constData(), AT_SYMLINK_NOFOLLOW | AT_STATX_DONT_SYNC,
                  STATX_INO | STATX_BTIME, &info) != 0 || !(info.stx_mask & STATX_INO))
            return {};
        if (info.stx_mask & STATX_BTIME)
            return QStringLiteral("b:%1:%2:%3").arg(info.stx_ino).arg(info.stx_btime.tv_sec).arg(info.stx_btime.tv_nsec);
        return QStringLiteral("d:%1:%2:%3").arg(info.stx_dev_major).arg(info.stx_dev_minor).arg(info.stx_ino);
    }

    bool matches(const QString &path, const QJsonObject &entry) const
    {
        const QString key = entry.value("identity").toString();
        return !key.isEmpty() && !color(entry.value("tag").toString()).isEmpty() && identity(path) == key;
    }

    QString customColor(const QString &id) const
    {
        for (const auto &value : custom) {
            const auto entry = value.toObject();
            if (entry.value("id").toString() == id)
                return entry.value("color").toString();
        }
        return {};
    }

    QJsonArray readCustom() const
    {
        QFile file(colorsFile);
        if (!file.open(QIODevice::ReadOnly) || file.size() > 65536)
            return {};
        static const QRegularExpression hex(QStringLiteral("^#[0-9a-fA-F]{6}$"));
        QJsonArray result;
        for (const auto &value : QJsonDocument::fromJson(file.readAll()).array()) {
            const auto entry = value.toObject();
            if (entry.value("id").toString().startsWith(QLatin1String("c-"))
                && hex.match(entry.value("color").toString()).hasMatch()
                && !entry.value("name").toString().isEmpty())
                result.append(QJsonObject{{"id", entry.value("id")}, {"name", entry.value("name").toString().left(40)},
                                          {"color", entry.value("color")}});
        }
        return result;
    }

    template <typename Edit>
    bool writeCustom(Edit edit)
    {
        {
            QLockFile lock(colorsFile + ".lock");
            if (!lock.tryLock(100))
                return false;
            QJsonArray list = readCustom();
            edit(list);
            QSaveFile file(colorsFile);
            const auto bytes = QJsonDocument(list).toJson(QJsonDocument::Compact);
            if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit())
                return false;
        }
        refresh();
        return true;
    }

    bool read(QJsonObject &result) const
    {
        QFile file(filename);
        if (!file.exists()) {
            result = {};
            return true;
        }
        if (!file.open(QIODevice::ReadOnly))
            return false;
        const auto document = QJsonDocument::fromJson(file.readAll());
        if (!document.isObject())
            return false;
        result = document.object();
        return true;
    }

    template <typename Edit>
    bool update(Edit edit)
    {
        {
            QLockFile lock(filename + ".lock");
            if (!lock.tryLock(100))
                return false;
            QJsonObject current;
            if (!read(current))
                return false;
            const auto before = current;
            edit(current);
            if (current != before) {
                QSaveFile file(filename);
                const auto bytes = QJsonDocument(current).toJson(QJsonDocument::Compact);
                if (!file.open(QIODevice::WriteOnly) ||
                    !file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner) ||
                    file.write(bytes) != bytes.size() || !file.commit())
                    return false;
            }
        }
        refresh();
        return true;
    }

    void refresh()
    {
        QJsonObject current;
        const QJsonArray colorsNow = readCustom();
        if (read(current) && (records != current || custom != colorsNow)) {
            records = current;
            custom = colorsNow;
            ++generation;
            emit changed();
        }
    }

    static QString stateDirectory()
    {
        const QString state = qEnvironmentVariable("XDG_STATE_HOME");
        return (QDir::isAbsolutePath(state) ? state : QDir::homePath() + "/.local/state") + "/omarchy-tweaks";
    }

    const QString directory = stateDirectory();
    const QString filename = directory + "/folio-etiquetas.json";
    const QString colorsFile = directory + "/folio-cores.json";
    QJsonArray custom;
    QFileSystemWatcher watcher;
    QJsonObject records;
    int generation = 0;
};
