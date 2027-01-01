#include "consolewindow.h"
#include "screenwidget.h"
#include "iml_link.h"

#include <QActionGroup>
#include <QCheckBox>
#include <QCloseEvent>
#include <QComboBox>
#include <QCoreApplication>
#include <QDialog>
#include <QDialogButtonBox>
#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QFormLayout>
#include <QHBoxLayout>
#include <QInputDialog>
#include <QLabel>
#include <QMenuBar>
#include <QMessageBox>
#include <QPushButton>
#include <QSettings>
#include <QStatusBar>

#include <signal.h>

static const int FRAME_MS = 8;          // ~120 frames a second at most, as fconsole
static const int WAIT_MS = 10000;       // for the server's SERVERALIVE
static const int POWEROFF_MS = 3000;    // for the answer to Power off

ConsoleWindow::ConsoleWindow(QWidget *a_parent) : QMainWindow(a_parent)
{
    setWindowTitle(tr("IML Qt Console"));
    m_screen = new ScreenWidget(this);
    setCentralWidget(m_screen);
    connect(m_screen, &ScreenWidget::keyCode, this, [this](int a_code) {
        if (m_state == Connected)
            iml_key(uint8_t(a_code));
    });
    connect(m_screen, &ScreenWidget::warmReset, this, &ConsoleWindow::warmReset);
    connect(m_screen, &ScreenWidget::powerOff, this, &ConsoleWindow::powerOff);
    m_status = new QLabel(this);
    statusBar()->addWidget(m_status, 1);

    // (no keyboard shortcuts or & mnemonics on the menus: Ctrl and Alt keys are the machine's)
    QMenu *l_m = menuBar()->addMenu(tr("Machine"));
    m_actConnect = l_m->addAction(tr("Connect to server..."), this, &ConsoleWindow::showConnectDialog);
    m_actDisconnect = l_m->addAction(tr("Disconnect"), this, &ConsoleWindow::disconnectServer);
    l_m->addSeparator();
    m_actReset = l_m->addAction(tr("Warm reset (Ctrl-Alt-End)"), this, &ConsoleWindow::warmReset);
    m_actPowerOff = l_m->addAction(tr("Power off (Ctrl-Alt-Q)"), this, &ConsoleWindow::powerOff);
    // the CPU's speed (IO_SPEED): shown as it is now each time the menu opens
    m_speedMenu = l_m->addMenu(tr("Speed"));
    m_speedGroup = new QActionGroup(this);
    static const int s_speeds[] = { 0, 1, 2, 4, 8, 16, 32, 64, 128, 255 };
    for (int l_mhz : s_speeds) {
        QAction *l_a = m_speedMenu->addAction(l_mhz ? tr("%1 MHz").arg(l_mhz) : tr("Full speed"));
        l_a->setCheckable(true);
        l_a->setData(l_mhz);
        m_speedGroup->addAction(l_a);
        if (!l_mhz)
            m_speedMenu->addSeparator();
    }
    m_speedMenu->addSeparator();
    m_actOtherSpeed = m_speedMenu->addAction(tr("Other..."), this, &ConsoleWindow::otherSpeed);
    m_actOtherSpeed->setCheckable(true);
    connect(m_speedMenu, &QMenu::aboutToShow, this, &ConsoleWindow::showSpeedMenu);
    connect(m_speedGroup, &QActionGroup::triggered, this, [this](QAction *a_a) {
        if (m_state == Connected) {
            iml_set_speed(a_a->data().toInt());
            setStatus(a_a->data().toInt() ? tr("Speed: %1 MHz").arg(a_a->data().toInt()) : tr("Speed: full"));
        }
    });
    l_m->addSeparator();
    l_m->addAction(tr("Quit"), this, &QWidget::close);

    l_m = menuBar()->addMenu(tr("Edit"));
    l_m->addAction(tr("Preferences..."), this, &ConsoleWindow::showPreferences);

    l_m = menuBar()->addMenu(tr("View"));
    m_actFull = l_m->addAction(tr("Full screen (F11)"));
    m_actFull->setCheckable(true);
    m_actFull->setShortcut(QKeySequence(Qt::Key_F11));     // (the machine gets no F keys)
    m_actFull->setShortcutContext(Qt::ApplicationShortcut);
    addAction(m_actFull);   // (the shortcut works with the menu bar hidden)
    connect(m_actFull, &QAction::toggled, this, &ConsoleWindow::toggleFullScreen);
    QMenu *l_sm = l_m->addMenu(tr("Scale"));
    m_scaleGroup = new QActionGroup(this);
    for (int i = 0; i <= PREFS_SCALE_MAX; ++i) {
        QAction *l_a = l_sm->addAction(i ? tr("%1x").arg(i) : tr("Fit to window"));
        l_a->setCheckable(true);
        l_a->setData(i);
        m_scaleGroup->addAction(l_a);
        if (!i)
            l_sm->addSeparator();
    }
    connect(m_scaleGroup, &QActionGroup::triggered, this, [this](QAction *a_a) {
        m_prefs.scale = a_a->data().toInt();
        m_prefs.save();
        applyPrefs();
    });

    m_prefs = Prefs::load();
    applyPrefs();

    QSettings l_s;
    if (!restoreGeometry(l_s.value("geometry").toByteArray()))
        resize(IML_SCREEN_W, IML_SCREEN_H + menuBar()->sizeHint().height()
            + statusBar()->sizeHint().height());
    QTimer::singleShot(0, this, &ConsoleWindow::fitWindowToScale);  // (once it's laid out)

    m_timer.setTimerType(Qt::PreciseTimer);
    connect(&m_timer, &QTimer::timeout, this, &ConsoleWindow::tick);
    setStatus(tr("Not connected"));
    updateActions();
    m_screen->setFocus();
}

ConsoleWindow::~ConsoleWindow()
{
    if (m_state != Idle)
        serverGone(QString(), true);
    stopProcess();
}

void ConsoleWindow::setStatus(const QString &a_text)
{
    m_status->setText(a_text);
}

void ConsoleWindow::setSoundOverride(const QString &a_sound)
{
    m_soundOverride = a_sound.isNull() ? QString("") : a_sound;
}

// the device to play on: the command line's, or the preferences'
QString ConsoleWindow::soundDevice() const
{
    return m_soundOverride.isNull() ? m_prefs.sound : m_soundOverride;
}

void ConsoleWindow::setSerialOverride(const QStringList &a_devices)
{
    for (int i = 0; i < IML_SERIAL_PORTS && i < a_devices.size(); ++i)
        m_serialOverride[i] = a_devices[i];
}

// a port's tty: the command line's, or the preferences'
QString ConsoleWindow::serialDevice(int a_port) const
{
    return m_serialOverride[a_port].isNull() ? m_prefs.serial[a_port] : m_serialOverride[a_port];
}

// tell the server the ports: all of them (just connected), or the ones that changed
void ConsoleWindow::openSerialPorts(bool a_all)
{
    for (int i = 0; i < IML_SERIAL_PORTS; ++i) {
        const QString l_dev = serialDevice(i);
        if (!a_all && l_dev == m_serialOpen[i])
            continue;
        m_serialOpen[i] = l_dev;
        if (iml_serial_open(i, l_dev.toLocal8Bit().constData()))
            setStatus(tr("Serial port %1: can't use %2").arg(i).arg(l_dev));
    }
}

void ConsoleWindow::showPreferences()
{
    Prefs l_shown = m_prefs;
    l_shown.sound = soundDevice();
    for (int i = 0; i < IML_SERIAL_PORTS; ++i)
        l_shown.serial[i] = serialDevice(i);
    PreferencesDialog l_dlg(l_shown, m_state == Connected, this);
    if (l_dlg.exec() != QDialog::Accepted)
        return;
    Prefs l_new = l_dlg.prefs();
    if (l_new.sound != l_shown.sound)
        m_soundOverride = QString();    // (chosen here: the command line's is done with)
    else
        l_new.sound = m_prefs.sound;    // (unchanged: keep the saved one)
    for (int i = 0; i < IML_SERIAL_PORTS; ++i) {
        if (l_new.serial[i] != l_shown.serial[i])
            m_serialOverride[i] = QString();
        else
            l_new.serial[i] = m_prefs.serial[i];
    }
    m_prefs = l_new;
    m_prefs.save();
    applyPrefs();
}

// a whole number scale: the window just big enough for the picture at that scale
void ConsoleWindow::fitWindowToScale()
{
    int l_s = m_prefs.scale;
    if (l_s <= 0 || isFullScreen() || isMaximized())
        return;
    QSize l_want(IML_SCREEN_W * l_s, IML_SCREEN_H * l_s);
    resize(size() + l_want - m_screen->size());
}

// the preferences, in effect now
void ConsoleWindow::applyPrefs()
{
    bool l_newScale = m_screen->scale() != m_prefs.scale;
    m_screen->setScale(m_prefs.scale);
    for (QAction *l_a : m_scaleGroup->actions())
        l_a->setChecked(l_a->data().toInt() == m_prefs.scale);
    m_screen->setSmooth(m_prefs.smooth);
    bool l_bar = m_prefs.statusBar && !isFullScreen();
    bool l_newBar = statusBar()->isVisible() != l_bar;
    statusBar()->setVisible(l_bar);
    if (l_newScale || l_newBar)
        QTimer::singleShot(0, this, &ConsoleWindow::fitWindowToScale);
    if (m_state == Connected && soundDevice() != m_soundPlaying) {
        m_soundPlaying = soundDevice();
        QByteArray l_snd = m_soundPlaying.toLocal8Bit();
        iml_set_sound(m_soundPlaying.isEmpty() ? nullptr : l_snd.constData());
        setStatus(tr("Sound: %1").arg(m_soundPlaying.isEmpty() ? tr("default") : m_soundPlaying));
    }
    if (m_state == Connected)
        openSerialPorts(false);
}

void ConsoleWindow::updateActions()
{
    m_actConnect->setEnabled(m_state == Idle);
    m_actDisconnect->setEnabled(m_state != Idle);
    m_actReset->setEnabled(m_state == Connected);
    m_actPowerOff->setEnabled(m_state == Connected);
    m_speedMenu->setEnabled(m_state == Connected);
    setWindowTitle(m_state == Connected ? tr("IML Qt Console - %1").arg(QFileInfo(m_server).fileName())
                                        : tr("IML Qt Console"));
}

// the servers this directory, or one above it, has (the first one found)
static QStringList knownServers()
{
    static const char *const l_names[] = { "m68k", "65816", "z80", "randvideo", "nearcolor", "kbdecho" };
    QStringList l_dirs = { QDir::currentPath() };
    QDir l_d(QCoreApplication::applicationDirPath());
    for (int i = 0; i < 3; ++i) {
        l_dirs << l_d.absolutePath();
        if (!l_d.cdUp())
            break;
    }
    for (const QString &l_dir : l_dirs) {
        QStringList l_found;
        for (const char *l_n : l_names) {
            QFileInfo l_f(QDir(l_dir), l_n);
            if (l_f.isFile() && l_f.isExecutable())
                l_found << l_f.absoluteFilePath();
        }
        if (!l_found.isEmpty())
            return l_found;
    }
    return {};
}

void ConsoleWindow::showConnectDialog()
{
    if (m_state != Idle)
        return;
    QSettings l_s;
    QDialog l_dlg(this);
    l_dlg.setWindowTitle(tr("Connect to an IML server"));
    auto *l_form = new QFormLayout(&l_dlg);

    auto *l_server = new QComboBox(&l_dlg);
    l_server->setEditable(true);
    l_server->setMinimumContentsLength(40);
    QStringList l_list = l_s.value("recent").toStringList();
    for (const QString &l_k : knownServers())
        if (!l_list.contains(l_k))
            l_list << l_k;
    l_server->addItems(l_list);
    auto *l_browse = new QPushButton(tr("Browse..."), &l_dlg);
    connect(l_browse, &QPushButton::clicked, &l_dlg, [&]() {
        QString l_f = QFileDialog::getOpenFileName(&l_dlg, tr("The server program"),
            QFileInfo(l_server->currentText()).absolutePath());
        if (!l_f.isEmpty())
            l_server->setCurrentText(l_f);
    });
    auto *l_row = new QHBoxLayout;
    l_row->addWidget(l_server, 1);
    l_row->addWidget(l_browse);
    l_form->addRow(tr("Server:"), l_row);

    auto *l_attach = new QCheckBox(tr("It is running already (started by hand): don't start it, only connect"), &l_dlg);
    l_attach->setChecked(l_s.value("attach", false).toBool());
    l_form->addRow(QString(), l_attach);

    auto *l_note = new QLabel(tr("The server's directory is the machine's: its ROMs, the token file and the volumes (vol0 ...)."), &l_dlg);
    l_note->setWordWrap(true);
    l_form->addRow(l_note);

    auto *l_buttons = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel, &l_dlg);
    l_buttons->button(QDialogButtonBox::Ok)->setText(tr("Connect"));
    connect(l_buttons, &QDialogButtonBox::accepted, &l_dlg, &QDialog::accept);
    connect(l_buttons, &QDialogButtonBox::rejected, &l_dlg, &QDialog::reject);
    l_form->addRow(l_buttons);

    if (l_dlg.exec() != QDialog::Accepted)
        return;
    QString l_path = l_server->currentText().trimmed();
    if (connectTo(l_path, l_attach->isChecked())) {
        QString l_abs = QFileInfo(l_path).absoluteFilePath();
        QStringList l_recent = l_s.value("recent").toStringList();
        l_recent.removeAll(l_abs);
        l_recent.prepend(l_abs);
        while (l_recent.size() > 8)
            l_recent.removeLast();
        l_s.setValue("recent", l_recent);
        l_s.setValue("attach", l_attach->isChecked());
    }
}

bool ConsoleWindow::connectTo(const QString &a_server, bool a_attach)
{
    if (m_state != Idle)
        return false;
    QFileInfo l_fi(a_server);
    if (a_server.isEmpty() || !l_fi.isFile() || !l_fi.isExecutable()) {
        QMessageBox::warning(this, tr("Connect"), tr("There's no server program %1.").arg(a_server));
        return false;
    }
    QString l_dir = l_fi.absolutePath();
    // the shared memory and the queues are found through the file "token" in the server's
    // directory (memio_driver.c quits the program when it isn't there, so look first)
    if (!QFileInfo(QDir(l_dir), "token").exists()) {
        QMessageBox::warning(this, tr("Connect"),
            tr("%1 has no file named token: it isn't an IML machine's directory.").arg(l_dir));
        return false;
    }
    stopProcess();      // (one left from before)
    QDir::setCurrent(l_dir);
    m_server = l_fi.absoluteFilePath();

    if (!a_attach) {
        // anything an earlier run left behind (a stale SERVERDEAD in the queue would end
        // this connection at once): gone before the server makes them anew
        iml_clean_ipc();
        m_process = new QProcess(this);
        m_process->setProgram(m_server);
        m_process->setWorkingDirectory(l_dir);
        m_process->setProcessChannelMode(QProcess::ForwardedChannels);  // its messages: the terminal's
        m_process->setInputChannelMode(QProcess::ForwardedInputChannel);
        connect(m_process, &QProcess::finished, this, &ConsoleWindow::processFinished);
        connect(m_process, &QProcess::errorOccurred, this, &ConsoleWindow::processError);
        m_process->start();
    }
    iml_startup();
    m_state = Waiting;
    m_waitClock.start();
    m_poweroffClock.invalidate();
    setStatus(tr("Waiting for %1 ...").arg(l_fi.fileName()));
    updateActions();
    m_timer.start(FRAME_MS);
    return true;
}

void ConsoleWindow::tick()
{
    // the server's messages: alive, gone, powered off, the sound
    for (;;) {
        int l_ev = iml_poll();
        if (l_ev == IML_EV_NONE)
            break;
        if (l_ev == IML_EV_SERVERALIVE && m_state == Waiting) {
            m_soundPlaying = soundDevice();
            QByteArray l_snd = m_soundPlaying.toLocal8Bit();
            iml_client_alive(m_soundPlaying.isEmpty() ? nullptr : l_snd.constData());
            m_state = Connected;
            m_screen->setConnected(true);
            m_screen->setFocus();
            setStatus(tr("Connected: %1    (F11 full screen)").arg(QDir::toNativeSeparators(m_server)));
            openSerialPorts(true);
            updateActions();
        } else if (l_ev == IML_EV_SERVERDEAD) {
            serverGone(tr("The server stopped."), false);
            return;
        } else if (l_ev == IML_EV_POWEROFF) {
            serverGone(tr("The machine was powered off."), false);
            return;
        }
    }
    if (m_state == Waiting) {
        if (m_waitClock.elapsed() > WAIT_MS) {
            serverGone(tr("The server didn't answer."), false);
            stopProcess();
        }
        return;
    }
    if (m_state != Connected)
        return;
    if (m_poweroffClock.isValid() && m_poweroffClock.elapsed() > POWEROFF_MS) {
        // no answer to Power off (a server from before it existed?): just leave
        serverGone(tr("Disconnected (no answer to Power off)."), true);
        return;
    }
    iml_render(reinterpret_cast<uint32_t *>(m_screen->image().bits()));
    m_screen->repaint();    // (at once: IO_VIDBUSY is $80 until the frame is on the screen)
    iml_frame_done();
    m_screen->setMouseHidden(iml_mouse_on());
    m_screen->setRelative(iml_mouse_rel());
}

void ConsoleWindow::serverGone(const QString &a_why, bool a_tell_server)
{
    if (m_state == Idle)
        return;
    m_timer.stop();
    iml_shutdown(a_tell_server && m_state == Connected);
    m_state = Idle;
    m_poweroffClock.invalidate();
    m_screen->setConnected(false);
    m_screen->clear();
    if (!a_why.isEmpty())
        setStatus(a_why);
    updateActions();
}

void ConsoleWindow::disconnectServer()
{
    // the server stops when the console leaves (CLIENTDEAD), as with fconsole
    serverGone(tr("Disconnected."), true);
    if (m_process && !m_process->waitForFinished(2000))
        stopProcess();
}

void ConsoleWindow::warmReset()
{
    if (m_state == Connected)
        iml_warm_reset();
}

void ConsoleWindow::powerOff()
{
    if (m_state == Connected && !m_poweroffClock.isValid()) {
        iml_request_poweroff();
        m_poweroffClock.start();
    }
}

// stop the server this console started, if it's still running: SIGINT, as Ctrl-C in its
// terminal (it cleans up: the shared memory, the queues), then harder
void ConsoleWindow::stopProcess()
{
    if (!m_process)
        return;
    QProcess *l_p = m_process;
    m_process = nullptr;
    l_p->disconnect(this);
    if (l_p->state() != QProcess::NotRunning) {
        ::kill(l_p->processId(), SIGINT);
        if (!l_p->waitForFinished(2000)) {
            l_p->kill();
            l_p->waitForFinished(1000);
        }
    }
    l_p->deleteLater();
}

void ConsoleWindow::processFinished()
{
    // what it said last (SERVERDEAD, POWEROFF) first; if that wasn't goodbye, it ended without
    // saying so (it crashed, or found no ROM ...)
    if (m_state != Idle)
        tick();
    if (m_state != Idle)
        serverGone(tr("The server ended (see the terminal for its messages)."), false);
}

void ConsoleWindow::processError(QProcess::ProcessError a_err)
{
    if (a_err == QProcess::FailedToStart) {
        serverGone(tr("The server couldn't be started: %1").arg(m_process ? m_process->errorString() : QString()), false);
        stopProcess();
    }
}

// the Speed menu: the speed as it is now checked (Other... when it isn't on the list)
void ConsoleWindow::showSpeedMenu()
{
    int l_now = iml_get_speed();
    bool l_listed = false;
    for (QAction *l_a : m_speedGroup->actions()) {
        bool l_on = l_a->data().toInt() == l_now;
        l_a->setChecked(l_on);
        l_listed |= l_on;
    }
    m_actOtherSpeed->setChecked(!l_listed);
    m_actOtherSpeed->setText(l_listed ? tr("Other...") : tr("Other... (now %1 MHz)").arg(l_now));
}

void ConsoleWindow::otherSpeed()
{
    if (m_state != Connected)
        return;
    bool l_ok = false;
    int l_now = iml_get_speed();
    int l_mhz = QInputDialog::getInt(this, tr("Speed"),
        tr("The CPU's speed in MHz (1-255; 0 for full speed):"), l_now ? l_now : 8, 0, 255, 1, &l_ok);
    if (!l_ok)
        return;
    iml_set_speed(l_mhz);
    setStatus(l_mhz ? tr("Speed: %1 MHz").arg(l_mhz) : tr("Speed: full"));
}

void ConsoleWindow::toggleFullScreen(bool a_on)
{
    menuBar()->setVisible(!a_on);
    statusBar()->setVisible(!a_on && m_prefs.statusBar);
    if (a_on)
        showFullScreen();
    else {
        showNormal();
        QTimer::singleShot(0, this, &ConsoleWindow::fitWindowToScale);
    }
}

void ConsoleWindow::closeEvent(QCloseEvent *a_e)
{
    if (!isFullScreen())
        QSettings().setValue("geometry", saveGeometry());
    if (m_state != Idle)
        serverGone(QString(), true);
    if (m_process && !m_process->waitForFinished(2000))
        stopProcess();
    stopProcess();
    a_e->accept();
}
