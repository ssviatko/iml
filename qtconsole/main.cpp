// qconsole: the IML console in Qt 6 (docs: qtconsole/README.md). It opens with an empty
// screen; Machine > Connect to server... starts a server (./m68k, ./65816 ...) and shows it.
#include "consolewindow.h"
#include "iml_link.h"

#include <QApplication>
#include <cstdio>
#include <QCommandLineParser>
#include <QStringList>
#include <QFileInfo>
#include <QSocketNotifier>
#include <QTimer>

#include <csignal>
#include <sys/socket.h>
#include <unistd.h>

// Ctrl-C (SIGINT), SIGTERM, SIGHUP: close the window as its close button does, so the server
// is told to go and the shared memory and queues are taken away. (Qt's default is to die at
// once, leaving the server running.) The handler only writes a byte; the loop does the rest
static int g_sigfd[2] = { -1, -1 };

static void on_signal(int)
{
    char l_c = 1;
    if (write(g_sigfd[0], &l_c, 1) < 0) {
    }
}

int main(int argc, char **argv)
{
    // relative mouse mode (docs/3d.md) puts the pointer back in the middle of the window,
    // which a Wayland client can't do: on a Wayland desktop, run under XWayland unless
    // QT_QPA_PLATFORM says otherwise
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM") && !qEnvironmentVariableIsEmpty("WAYLAND_DISPLAY")
        && !qEnvironmentVariableIsEmpty("DISPLAY"))
        qputenv("QT_QPA_PLATFORM", "xcb");
    QApplication l_app(argc, argv);
    QCoreApplication::setOrganizationName("IML");
    QCoreApplication::setApplicationName("qconsole");

    QCommandLineParser l_p;
    l_p.setApplicationDescription("The IML console (Qt). Without -e it opens with no server: Machine > Connect to server...");
    l_p.addHelpOption();
    QCommandLineOption l_exec({ "e", "exec" }, "Start SERVER (./m68k, ./65816 ...) and connect to it.", "SERVER");
    QCommandLineOption l_attach({ "a", "attach" }, "Connect to SERVER, which is running already (don't start it).", "SERVER");
    QCommandLineOption l_dev({ "d", "sound-device" }, "The ALSA device for the sound, this run only (default: the one in Preferences).", "NAME");
    QCommandLineOption l_none({ "n", "no-sound" }, "No sound device: the sounds play in silence.");
    QCommandLineOption l_serial({ "S", "serial" }, "A serial port for this run only; up to 4 times, port 0 first (default: the ones in Preferences).", "DEVICE");
    l_p.addOptions({ l_exec, l_attach, l_dev, l_none, l_serial });
    l_p.process(l_app);

    ConsoleWindow l_win;
    l_win.show();

    if (socketpair(AF_UNIX, SOCK_STREAM, 0, g_sigfd) == 0) {
        auto *l_sn = new QSocketNotifier(g_sigfd[1], QSocketNotifier::Read, &l_win);
        QObject::connect(l_sn, &QSocketNotifier::activated, &l_win, [&l_win]() {
            char l_c;
            if (read(g_sigfd[1], &l_c, 1) < 0) {
            }
            l_win.close();
        });
        struct sigaction l_sa = {};
        l_sa.sa_handler = on_signal;
        sigemptyset(&l_sa.sa_mask);
        l_sa.sa_flags = SA_RESTART;
        sigaction(SIGINT, &l_sa, nullptr);
        sigaction(SIGTERM, &l_sa, nullptr);
        sigaction(SIGHUP, &l_sa, nullptr);
    }
    if (l_p.isSet(l_serial)) {
        QStringList l_ports;
        for (const QString &l_d : l_p.values(l_serial)) {
            // (absolute now: connecting moves to the server's directory)
            l_ports << QFileInfo(l_d).absoluteFilePath();
            if (iml_serial_check(l_ports.last().toLocal8Bit().constData()))
                return 1;
        }
        if (l_ports.size() > IML_SERIAL_PORTS) {
            fprintf(stderr, "qconsole: %d serial ports at most\n", IML_SERIAL_PORTS);
            return 1;
        }
        l_win.setSerialOverride(l_ports);
    }
    if (l_p.isSet(l_none))
        l_win.setSoundOverride("none");
    else if (l_p.isSet(l_dev))
        l_win.setSoundOverride(l_p.value(l_dev));
    if (l_p.isSet(l_exec) || l_p.isSet(l_attach)) {
        bool l_att = !l_p.isSet(l_exec);
        QString l_server = l_att ? l_p.value(l_attach) : l_p.value(l_exec);
        QTimer::singleShot(0, &l_win, [&l_win, l_server, l_att]() {
            l_win.connectTo(l_server, l_att);
        });
    }
    return l_app.exec();
}
