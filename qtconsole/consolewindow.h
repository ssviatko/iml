// The console's window: the screen, the menus, and the connection to a server (the program
// it starts, the shared memory and the message queues).
#ifndef CONSOLEWINDOW_H
#define CONSOLEWINDOW_H

#include <QElapsedTimer>
#include <QMainWindow>
#include <QStringList>
#include <QProcess>
#include <QTimer>

#include "preferencesdialog.h"

class QAction;
class QActionGroup;
class QLabel;
class QMenu;
class ScreenWidget;

class ConsoleWindow : public QMainWindow
{
    Q_OBJECT
public:
    explicit ConsoleWindow(QWidget *a_parent = nullptr);
    ~ConsoleWindow() override;

    // start A_SERVER (a program; its directory is the machine's: token, ROMs, vol0 ...) and
    // connect to it. A_ATTACH: it is running already (started by hand), don't start it
    bool connectTo(const QString &a_server, bool a_attach);
    // the sound device for this run only (the command line's -d, -n), not saved
    void setSoundOverride(const QString &a_sound);
    // the serial ports for this run only (the command line's -S, port 0 first), not saved
    void setSerialOverride(const QStringList &a_devices);

protected:
    void closeEvent(QCloseEvent *a_e) override;

private slots:
    void showConnectDialog();
    void showPreferences();
    void disconnectServer();
    void warmReset();
    void powerOff();
    void tick();
    void processFinished();
    void processError(QProcess::ProcessError a_err);
    void toggleFullScreen(bool a_on);
    void showSpeedMenu();
    void otherSpeed();
    void fitWindowToScale();

private:
    enum State { Idle, Waiting, Connected };
    void serverGone(const QString &a_why, bool a_tell_server);
    void stopProcess();
    void updateActions();
    void setStatus(const QString &a_text);
    void applyPrefs();
    QString soundDevice() const;
    QString serialDevice(int a_port) const;
    void openSerialPorts(bool a_all);

    ScreenWidget *m_screen;
    QLabel *m_status;
    QTimer m_timer;
    QProcess *m_process = nullptr;
    State m_state = Idle;
    QString m_server;           // what's connected (for the title)
    Prefs m_prefs;
    QString m_soundOverride;    // (null: none)
    QString m_soundPlaying;     // the device the sound was started on (while connected)
    QString m_serialOverride[IML_SERIAL_PORTS];     // (null: none)
    QString m_serialOpen[IML_SERIAL_PORTS];         // what the server was last given
    QElapsedTimer m_waitClock;  // since the connect started (Waiting)
    QElapsedTimer m_poweroffClock;  // since Power off was asked (invalid: not asked)

    QAction *m_actConnect, *m_actDisconnect, *m_actReset, *m_actPowerOff;
    QAction *m_actFull;
    QMenu *m_speedMenu;
    QActionGroup *m_speedGroup;
    QAction *m_actOtherSpeed;
    QActionGroup *m_scaleGroup;
};

#endif // CONSOLEWINDOW_H
