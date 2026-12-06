#include "imagecache.hpp"

#include <qcryptographichash.h>
#include <qcoreapplication.h>
#include <qfile.h>
#include <qfileinfo.h>
#include <qstandardpaths.h>

#include <algorithm>
#include <bit>

#include "imagecacheworker.hpp"

namespace caelestia::shell::multimedia {

using Qt::StringLiterals::operator""_s;

namespace {

constexpr unsigned k_minStep = 4;
constexpr unsigned k_stepsPerOctave = 16;
constexpr QStringView k_version = u"3";

QString cacheDir() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/caelestia/multimedia/image"_s;
}

// Steps scale with the value so the excess stays within 1/k_stepsPerOctave of it
int roundUp(int value) {
    const auto v = static_cast<unsigned>(std::max(value, 1));
    const auto step = std::max(k_minStep, std::bit_floor(v / k_stepsPerOctave));
    return static_cast<int>((v + step - 1) / step * step);
}

} // namespace

ImageCache* ImageCache::instance() {
    static ImageCache s_instance;
    return &s_instance;
}

ImageCache::ImageCache()
    : m_dir(cacheDir())
    , m_worker(new ImageCacheWorker(m_dir)) {
    m_thread.setObjectName(QStringLiteral("caelestia-cache"));
    m_worker->moveToThread(&m_thread);
    QObject::connect(&m_thread, &QThread::finished, m_worker, &QObject::deleteLater);
    // The static cache outlives QCoreApplication. Finish SQL work while Qt's
    // database registry still exists, not during static destruction afterwards.
    QObject::connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, &m_thread, [this] {
        shutdown();
    });
    m_thread.start(QThread::LowPriority);
    QMetaObject::invokeMethod(m_worker, &ImageCacheWorker::open, Qt::QueuedConnection);
}

ImageCache::~ImageCache() {
    shutdown();
}

void ImageCache::shutdown() {
    m_thread.quit();
    m_thread.wait();
}

QSize ImageCache::bucketFor(const QSize& devicePixels) {
    return { roundUp(devicePixels.width()), roundUp(devicePixels.height()) };
}

QString ImageCache::keyFor(const QString& path, const QSize& bucket, Qt::AspectRatioMode mode) {
    const QFileInfo info(path);
    if (!info.exists())
        return {};

    const auto raw = u"%1|%2|%3|%4x%5|%6|%7"_s.arg(info.absoluteFilePath(),
        QString::number(info.lastModified().toSecsSinceEpoch()), QString::number(info.size()),
        QString::number(bucket.width()), QString::number(bucket.height()), QString::number(mode), k_version.toString());
    return QString::fromLatin1(QCryptographicHash::hash(raw.toUtf8(), QCryptographicHash::Sha256).toHex());
}

QUrl ImageCache::lookup(const QString& key) const {
    if (key.isEmpty())
        return {};

    const auto path = m_dir + u'/' + key + u".ktx"_s;
    if (!QFile::exists(path))
        return {};

    if (m_thread.isRunning())
        QMetaObject::invokeMethod(
        m_worker,
        [worker = m_worker, key] {
            worker->touch(key);
        },
        Qt::QueuedConnection);
    return QUrl::fromLocalFile(path);
}

void ImageCache::store(const QString& key, const QString& path, const QSize& bucket, Qt::AspectRatioMode mode) {
    if (key.isEmpty() || !m_thread.isRunning())
        return;

    QMetaObject::invokeMethod(
        m_worker,
        [worker = m_worker, key, path, bucket, mode] {
            worker->storeFile(key, path, bucket, mode);
        },
        Qt::QueuedConnection);
}

void ImageCache::store(const QString& key, const QImage& image, const QSize& bucket, Qt::AspectRatioMode mode) {
    if (key.isEmpty() || !m_thread.isRunning())
        return;

    QMetaObject::invokeMethod(
        m_worker,
        [worker = m_worker, key, image, bucket, mode] {
            worker->storeImage(key, image, bucket, mode);
        },
        Qt::QueuedConnection);
}

} // namespace caelestia::shell::multimedia
