// qconsole: the IML console in Qt 6 (docs: qtconsole/README.md). It opens with an empty
// screen; Machine > Connect to server... starts a server (./m68k, ./65816 ...) and shows it.
#include "consolewindow.h"

#include <QApplication>
#include <QCommandLineParser>
#include <QTimer>

int main(int argc, char **argv)
{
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
    l_p.addOptions({ l_exec, l_attach, l_dev, l_none });
    l_p.process(l_app);

    ConsoleWindow l_win;
    l_win.show();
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
