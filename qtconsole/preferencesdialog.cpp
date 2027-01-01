#include "preferencesdialog.h"
#include "iml_link.h"

#include <QCheckBox>
#include <QComboBox>
#include <QDialogButtonBox>
#include <QDir>
#include <QFileInfo>
#include <QFormLayout>
#include <QLabel>
#include <QPushButton>
#include <QSettings>
#include <QTabWidget>
#include <QVBoxLayout>

Prefs Prefs::load()
{
    QSettings s;
    Prefs p;
    p.sound = s.value("sound", QString()).toString();
    for (int i = 0; i < IML_SERIAL_PORTS; ++i)
        p.serial[i] = s.value(QStringLiteral("serial%1").arg(i), QString()).toString();
    // ("scale960": times 960 x 544. The old "scale" was times 480 x 272: half, rounded up)
    int l_old = s.value("scale", 0).toInt();
    p.scale = qBound(0, s.value("scale960", l_old > 0 ? (l_old + 1) / 2 : 0).toInt(), PREFS_SCALE_MAX);
    p.smooth = s.value("smooth", false).toBool();
    p.statusBar = s.value("statusbar", true).toBool();
    return p;
}

void Prefs::save() const
{
    QSettings s;
    s.setValue("sound", sound);
    for (int i = 0; i < IML_SERIAL_PORTS; ++i)
        s.setValue(QStringLiteral("serial%1").arg(i), serial[i]);
    s.setValue("scale960", scale);
    s.setValue("smooth", smooth);
    s.setValue("statusbar", statusBar);
}

PreferencesDialog::PreferencesDialog(const Prefs &a_prefs, bool a_connected, QWidget *a_parent)
    : QDialog(a_parent)
{
    setWindowTitle(tr("Preferences"));
    auto *l_top = new QVBoxLayout(this);
    auto *l_tabs = new QTabWidget(this);
    l_top->addWidget(l_tabs);

    // Sound
    auto *l_page = new QWidget(l_tabs);
    auto *l_form = new QFormLayout(l_page);
    m_device = new QComboBox(l_page);
    m_device->setEditable(true);   // (a name that isn't listed: plughw:1,0 ...)
    m_device->setMinimumContentsLength(32);
    auto *l_refresh = new QPushButton(tr("Look again"), l_page);
    connect(l_refresh, &QPushButton::clicked, this, [this]() { fillDevices(m_device->currentText()); });
    auto *l_row = new QHBoxLayout;
    l_row->addWidget(m_device, 1);
    l_row->addWidget(l_refresh);
    l_form->addRow(tr("Output device:"), l_row);
    m_deviceNote = new QLabel(l_page);
    m_deviceNote->setWordWrap(true);
    l_form->addRow(m_deviceNote);
    if (a_connected) {
        auto *l_n = new QLabel(tr("A new device takes over at once; what is playing now stops."), l_page);
        l_n->setWordWrap(true);
        l_form->addRow(l_n);
    }
    fillDevices(a_prefs.sound);
    l_tabs->addTab(l_page, tr("Sound"));

    // Serial
    l_page = new QWidget(l_tabs);
    l_form = new QFormLayout(l_page);
    for (int i = 0; i < IML_SERIAL_PORTS; ++i) {
        m_serial[i] = new QComboBox(l_page);
        m_serial[i]->setEditable(true);    // (a path that isn't listed: /dev/pts/3 ...)
        m_serial[i]->setMinimumContentsLength(32);
        fillPort(i, a_prefs.serial[i]);
        l_form->addRow(tr("Port %1:").arg(i), m_serial[i]);
    }
    l_refresh = new QPushButton(tr("Look again"), l_page);
    connect(l_refresh, &QPushButton::clicked, this, [this]() {
        Prefs l_now = prefs();
        for (int i = 0; i < IML_SERIAL_PORTS; ++i)
            fillPort(i, l_now.serial[i]);
    });
    l_row = new QHBoxLayout;
    l_row->addStretch(1);
    l_row->addWidget(l_refresh);
    l_form->addRow(l_row);
    auto *l_note = new QLabel(tr("The speed and format are the program's to set. Using a device "
                                 "needs the dialout group (Arch: uucp)."), l_page);
    l_note->setWordWrap(true);
    l_form->addRow(l_note);
    l_tabs->addTab(l_page, tr("Serial"));

    // Display
    l_page = new QWidget(l_tabs);
    l_form = new QFormLayout(l_page);
    m_scale = new QComboBox(l_page);
    m_scale->addItem(tr("Fit to window (any size; bars keep the shape)"), 0);
    for (int i = 1; i <= PREFS_SCALE_MAX; ++i)
        m_scale->addItem(tr("%1x  (%2 x %3)").arg(i).arg(IML_SCREEN_W * i).arg(IML_SCREEN_H * i), i);
    m_scale->setCurrentIndex(m_scale->findData(a_prefs.scale));
    l_form->addRow(tr("Scale:"), m_scale);
    m_smooth = new QCheckBox(tr("Smooth scaling (softer pixels; off: sharp, some a little wider than others)"), l_page);
    m_smooth->setChecked(a_prefs.smooth);
    l_form->addRow(m_smooth);
    m_statusBar = new QCheckBox(tr("Status bar"), l_page);
    m_statusBar->setChecked(a_prefs.statusBar);
    l_form->addRow(m_statusBar);
    l_tabs->addTab(l_page, tr("Display"));

    auto *l_buttons = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel, this);
    connect(l_buttons, &QDialogButtonBox::accepted, this, &QDialog::accept);
    connect(l_buttons, &QDialogButtonBox::rejected, this, &QDialog::reject);
    l_top->addWidget(l_buttons);
}

static void addDevice(const char *a_name, const char *a_desc, void *a_ctx)
{
    auto *l_box = static_cast<QComboBox *>(a_ctx);
    QString l_desc = QString::fromLocal8Bit(a_desc).replace('\n', QStringLiteral(" - "));
    QString l_name = QString::fromLocal8Bit(a_name);
    if (l_name == "default" || l_name == "null")
        return;     // (the two at the top already)
    l_box->addItem(l_desc.isEmpty() ? l_name : l_name + "    (" + l_desc + ")", l_name);
}

// the list: the default, none, then what ALSA has; A_CURRENT chosen (added when not there)
void PreferencesDialog::fillDevices(const QString &a_current)
{
    // (the box shows "name (description)"; the item's data is the name itself)
    QString l_cur = a_current;
    int l_i = m_device->findText(a_current);
    if (l_i >= 0)
        l_cur = m_device->itemData(l_i).toString();
    m_device->clear();
    m_device->addItem(tr("default    (the system's default output)"), QString());
    m_device->addItem(tr("none    (no sound device: the sounds play in silence)"), QStringLiteral("none"));
    int l_n = m_device->count();
    if (iml_list_sound_devices(addDevice, m_device)) {
        m_deviceNote->setText(m_device->count() > l_n
            ? tr("pipewire or pulse play through the desktop's sound (Bluetooth too).")
            : tr("ALSA listed no output devices."));
    } else {
        m_deviceNote->setText(tr("This console was built without ALSA, so it plays in silence "
                                 "(install libasound2-dev or alsa-lib and build it again)."));
    }
    l_i = m_device->findData(l_cur);
    if (l_i < 0) {
        m_device->addItem(l_cur, l_cur);
        l_i = m_device->count() - 1;
    }
    m_device->setCurrentIndex(l_i);
}

// a port's list: none, then the ttys there are; A_CURRENT chosen (added when not there)
void PreferencesDialog::fillPort(int a_port, const QString &a_current)
{
    QComboBox *l_box = m_serial[a_port];
    l_box->clear();
    l_box->addItem(tr("none"), QString());
    // (by-id first: those names stay the same however the adapters are plugged in)
    const QDir::Filters l_kind = QDir::System | QDir::Files | QDir::NoDotAndDotDot;
    for (const QFileInfo &l_f : QDir("/dev/serial/by-id").entryInfoList(l_kind, QDir::Name))
        l_box->addItem(l_f.fileName() + "    (" + l_f.canonicalFilePath() + ")", l_f.absoluteFilePath());
    const QStringList l_names = { "ttyUSB*", "ttyACM*", "ttyS*" };
    for (const QString &l_pattern : l_names)
        for (const QString &l_n : QDir("/dev").entryList({ l_pattern }, l_kind, QDir::Name))
            l_box->addItem("/dev/" + l_n, "/dev/" + l_n);
    int l_i = l_box->findData(a_current);
    if (l_i < 0) {
        l_box->addItem(a_current, a_current);
        l_i = l_box->count() - 1;
    }
    l_box->setCurrentIndex(l_i);
}

Prefs PreferencesDialog::prefs() const
{
    Prefs p;
    // a listed device: its name; anything typed: as typed
    int l_i = m_device->findText(m_device->currentText());
    p.sound = l_i >= 0 ? m_device->itemData(l_i).toString() : m_device->currentText().trimmed();
    for (int i = 0; i < IML_SERIAL_PORTS; ++i) {
        const QString l_text = m_serial[i]->currentText();
        l_i = m_serial[i]->findText(l_text);
        p.serial[i] = l_i >= 0 ? m_serial[i]->itemData(l_i).toString() : l_text.trimmed();
    }
    p.scale = m_scale->currentData().toInt();
    p.smooth = m_smooth->isChecked();
    p.statusBar = m_statusBar->isChecked();
    return p;
}
