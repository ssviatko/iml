// Edit > Preferences: the console's settings, a page each (Sound, Serial, Display). A new setting:
// a member in Prefs, its load/save in Prefs, a control on a page (or a new page), and the
// window applying it (ConsoleWindow::applyPrefs).
#ifndef PREFERENCESDIALOG_H
#define PREFERENCESDIALOG_H

#include <QDialog>
#include <QString>

#include "iml_link.h"

class QCheckBox;
class QComboBox;
class QLabel;

struct Prefs
{
    QString sound;          // the ALSA device: "" the default, "none" no sound
    QString serial[IML_SERIAL_PORTS];   // each port's tty, "" none
    int scale = 0;          // 0 fit to the window (any scale, bars at the sides), 1-4 times
    bool smooth = false;    // smooth (filtered) scaling instead of sharp pixels
    bool statusBar = true;

    static Prefs load();    // (QSettings)
    void save() const;
};

#define PREFS_SCALE_MAX 4

class PreferencesDialog : public QDialog
{
    Q_OBJECT
public:
    PreferencesDialog(const Prefs &a_prefs, bool a_connected, QWidget *a_parent = nullptr);
    Prefs prefs() const;

private:
    void fillDevices(const QString &a_current);
    void fillPort(int a_port, const QString &a_current);

    QComboBox *m_device;
    QLabel *m_deviceNote;
    QComboBox *m_serial[IML_SERIAL_PORTS];
    QComboBox *m_scale;
    QCheckBox *m_smooth;
    QCheckBox *m_statusBar;
};

#endif // PREFERENCESDIALOG_H
