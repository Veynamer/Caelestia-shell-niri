#pragma once

#include <qcoreapplication.h>
#include <qdebug.h>
#include <qthread.h>
#include <qthreadpool.h>

#ifdef Q_OS_LINUX
#include <linux/ioprio.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <unistd.h>

#include <cerrno>
#endif

namespace util {

// Only call on dedicated background workers, never on Qt's global pool: Linux
// nice is per-thread, and lowering it cannot generally be undone unprivileged.
inline void lowerBackgroundPriority() {
    if (QThread::isMainThread()) {
        qWarning("caelestia.background: refusing to lower the GUI thread priority");
        return;
    }

    thread_local bool prepared = false;
    if (prepared)
        return;
    prepared = true;

    QThread::currentThread()->setPriority(QThread::LowPriority);
#ifdef Q_OS_LINUX
    errno = 0;
    const int current = getpriority(PRIO_PROCESS, 0);
    if (errno == 0 && current < 10 && setpriority(PRIO_PROCESS, 0, 10) != 0)
        qErrnoWarning("caelestia.background: unable to lower worker CPU priority");

    const auto rawIo = syscall(SYS_ioprio_get, IOPRIO_WHO_PROCESS, 0);
    if (rawIo >= 0) {
        const auto io = static_cast<unsigned long>(rawIo);
        if (IOPRIO_PRIO_CLASS(io) != IOPRIO_CLASS_IDLE &&
            (IOPRIO_PRIO_CLASS(io) != IOPRIO_CLASS_BE || IOPRIO_PRIO_DATA(io) < 7)) {
            if (syscall(SYS_ioprio_set, IOPRIO_WHO_PROCESS, 0, IOPRIO_PRIO_VALUE(IOPRIO_CLASS_BE, 7)) != 0)
                qErrnoWarning("caelestia.background: unable to lower worker I/O priority");
        }
    }
#endif
}

// Obtain on the GUI thread. Find the app-owned pool rather than using a static:
// this header is shared by several plugin DSOs, which must use the same queue.
inline QThreadPool* backgroundPool() {
    auto* const app = QCoreApplication::instance();
    Q_ASSERT(app && QThread::currentThread() == app->thread());
    const auto name = QStringLiteral("caelestia-background");
    auto* pool = app->findChild<QThreadPool*>(name, Qt::FindDirectChildrenOnly);
    if (!pool) {
        pool = new QThreadPool(app);
        pool->setObjectName(name);
        pool->setMaxThreadCount(1);
        pool->setThreadPriority(QThread::LowPriority);
        QObject::connect(app, &QCoreApplication::aboutToQuit, pool, [pool] {
            pool->clear();
            pool->waitForDone();
        });
    }
    return pool;
}

} // namespace util
