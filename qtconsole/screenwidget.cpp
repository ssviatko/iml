#include "screenwidget.h"
#include "iml_link.h"

#include <QCursor>
#include <QFocusEvent>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QPainter>
#include <QWheelEvent>

ScreenWidget::ScreenWidget(QWidget *a_parent)
    : QWidget(a_parent), m_image(IML_SCREEN_W, IML_SCREEN_H, QImage::Format_ARGB32)
{
    clear();
    setFocusPolicy(Qt::StrongFocus);
    setMouseTracking(true);     // the moves without a button down too
    setAttribute(Qt::WA_OpaquePaintEvent);
    setMinimumSize(IML_SCREEN_W / 4, IML_SCREEN_H / 4);
}

void ScreenWidget::clear()
{
    m_image.fill(Qt::black);
    update();
}

void ScreenWidget::setConnected(bool a_on)
{
    m_connected = a_on;
    if (!a_on) {
        setRelative(false);
        setMouseHidden(false);
    }
    update();
}

void ScreenWidget::setRelative(bool a_on)
{
    if (a_on == m_rel)
        return;
    m_rel = a_on;
    if (a_on) {
        grabMouse(Qt::BlankCursor);
        m_relLast = rect().center();
        m_relWarping = false;
        QCursor::setPos(mapToGlobal(m_relLast));
    } else {
        releaseMouse();
    }
}

// relative mode: the pointer back to the middle (see mouseMoveEvent)
void ScreenWidget::warpToMiddle(quint64 a_time)
{
    if (!m_relWarping)
        m_relPre = m_relLast;
    m_relWarping = true;
    m_relSince = a_time;
    QCursor::setPos(mapToGlobal(rect().center()));
}

void ScreenWidget::setScale(int a_scale)
{
    m_scale = a_scale;
    update();
}

void ScreenWidget::setSmooth(bool a_on)
{
    m_smooth = a_on;
    update();
}

void ScreenWidget::setMouseHidden(bool a_hidden)
{
    if (a_hidden == m_mouseHidden)
        return;
    m_mouseHidden = a_hidden;
    if (a_hidden)
        setCursor(Qt::BlankCursor);
    else
        unsetCursor();
}

QRectF ScreenWidget::pictureRect() const
{
    // the largest scale that fits both ways; the rest of the widget is the bars
    qreal l_scale = qMin(qreal(width()) / IML_SCREEN_W, qreal(height()) / IML_SCREEN_H);
    if (m_scale > 0 && l_scale >= 1)
        l_scale = qMin(m_scale, int(l_scale));  // (whole numbers: the chosen one, if it fits)
    qreal l_w = IML_SCREEN_W * l_scale, l_h = IML_SCREEN_H * l_scale;
    return QRectF((width() - l_w) / 2, (height() - l_h) / 2, l_w, l_h);
}

void ScreenWidget::paintEvent(QPaintEvent *)
{
    QPainter p(this);
    p.fillRect(rect(), Qt::black);
    QRectF l_r = pictureRect();
    p.setRenderHint(QPainter::SmoothPixmapTransform, m_smooth);
    p.drawImage(l_r, m_image);
    if (!m_connected) {
        p.setPen(QColor(0xaa, 0xaa, 0xaa));
        QFont l_f = font();
        l_f.setPointSizeF(qMax(9.0, l_r.height() / 30));
        p.setFont(l_f);
        p.drawText(l_r, Qt::AlignCenter,
            tr("No server connected\n\nMachine > Connect to server..."));
    }
}

void ScreenWidget::keyPressEvent(QKeyEvent *a_e)
{
    if (!m_connected) {
        QWidget::keyPressEvent(a_e);
        return;
    }
    if (!a_e->isAutoRepeat()) {
        iml_key_event(int(a_e->nativeScanCode()), 1);   // (the key map: one press per key held)
        if (m_rel && a_e->key() == Qt::Key_Escape)
            iml_mouse_rel_off();                        // (Esc leaves relative mode)
    }
    Qt::KeyboardModifiers l_mod = a_e->modifiers();
    bool l_ctrl = l_mod & Qt::ControlModifier, l_alt = l_mod & Qt::AltModifier;
    int l_key = a_e->key();
    if (l_ctrl && l_alt && !(l_mod & Qt::ShiftModifier) && l_key == Qt::Key_End) {
        emit warmReset();
        return;
    }
    if (l_ctrl && l_alt && l_key == Qt::Key_Q) {
        emit powerOff();
        return;
    }
    int l_code = -1;
    switch (l_key) {    // the codes fconsole sends
        case Qt::Key_Left: l_code = 0x08; break;
        case Qt::Key_Up: l_code = 0x09; break;
        case Qt::Key_Down: l_code = 0x0a; break;
        case Qt::Key_Right: l_code = 0x0b; break;
        case Qt::Key_PageUp: l_code = 0x12; break;
        case Qt::Key_PageDown: l_code = 0x03; break;
        case Qt::Key_Insert: l_code = 0x16; break;
        case Qt::Key_Return: case Qt::Key_Enter: l_code = 0x0d; break;
        case Qt::Key_Backspace: l_code = 0x08; break;
        case Qt::Key_Tab: case Qt::Key_Backtab: l_code = 0x15; break;  // ctrl-U (0x09 is the up arrow)
        case Qt::Key_Escape: l_code = 0x1b; break;
        case Qt::Key_Delete: l_code = 0x7f; break;
        default:
            if (l_ctrl && l_key >= Qt::Key_A && l_key <= Qt::Key_Z)
                l_code = l_key - Qt::Key_A + 1;     // Ctrl-A ... Ctrl-Z
            else if (l_ctrl && l_key >= Qt::Key_BracketLeft && l_key <= Qt::Key_Underscore)
                l_code = l_key - Qt::Key_At;        // Ctrl-[ \ ] ^ _
            else if (l_ctrl && l_key == Qt::Key_At)
                l_code = 0;
            else {
                QString l_t = a_e->text();
                if (l_t.size() == 1 && l_t.at(0).unicode() < 0x100)
                    l_code = l_t.at(0).unicode();   // (Latin-1, as X's XLookupString gives)
            }
            break;
    }
    if (l_code >= 0)
        emit keyCode(l_code);
}

void ScreenWidget::keyReleaseEvent(QKeyEvent *a_e)
{
    if (m_connected && !a_e->isAutoRepeat())
        iml_key_event(int(a_e->nativeScanCode()), 0);
    QWidget::keyReleaseEvent(a_e);
}

void ScreenWidget::focusOutEvent(QFocusEvent *a_e)
{
    // every key counts as let go, and relative mode ends
    if (m_connected) {
        iml_keys_up();
        iml_mouse_rel_off();
    }
    QWidget::focusOutEvent(a_e);
}

// window position -> the 960 x 544 picture (false: not connected)
bool ScreenWidget::toPicture(const QPointF &a_pos, int &a_x, int &a_y) const
{
    if (!m_connected)
        return false;
    QRectF l_r = pictureRect();
    if (l_r.width() <= 0 || l_r.height() <= 0)
        return false;
    a_x = int((a_pos.x() - l_r.x()) * IML_SCREEN_W / l_r.width());
    a_y = int((a_pos.y() - l_r.y()) * IML_SCREEN_H / l_r.height());
    return true;    // (iml_mouse clamps a point on the bars to the picture's edge)
}

int ScreenWidget::buttonNumber(Qt::MouseButton a_b)
{
    switch (a_b) {  // X's numbers, as the machine knows them
        case Qt::LeftButton: return 1;
        case Qt::MiddleButton: return 2;
        case Qt::RightButton: return 3;
        case Qt::BackButton: return 8;
        case Qt::ForwardButton: return 9;
        default: return 0;
    }
}

void ScreenWidget::mousePressEvent(QMouseEvent *a_e)
{
    int x, y, b = buttonNumber(a_e->button());
    if (b && toPicture(a_e->position(), x, y))
        iml_mouse(IML_MOUSE_PRESS, b, x, y);
}

void ScreenWidget::mouseReleaseEvent(QMouseEvent *a_e)
{
    int x, y, b = buttonNumber(a_e->button());
    if (b && toPicture(a_e->position(), x, y))
        iml_mouse(IML_MOUSE_RELEASE, b, x, y);
}

void ScreenWidget::mouseMoveEvent(QMouseEvent *a_e)
{
    if (m_rel) {
        // the motion since the last move; back to the middle when it strays. After a warp,
        // moves from before it can still arrive (late, under XWayland, whose warp may also
        // land a pixel off the middle or be lost): each is measured from the nearer of
        // where the pointer was before the warp and the middle. One still near the old
        // place 100 ms on means the warp was lost: warp again
        QPoint l_p = a_e->position().toPoint();
        QPoint l_c = rect().center();
        QPoint l_d;
        if (m_relWarping) {
            QPoint l_fp = l_p - m_relPre, l_fc = l_p - l_c;
            if (QPoint::dotProduct(l_fp, l_fp) < QPoint::dotProduct(l_fc, l_fc)) {
                m_relPre = l_p;     // (from before the warp)
                if (!l_fp.isNull())
                    iml_mouse_motion(l_fp.x(), l_fp.y(), 0);
                if (a_e->timestamp() - m_relSince > 100)
                    warpToMiddle(a_e->timestamp());
                return;
            }
            l_d = l_fc;             // (the first from after it)
            m_relWarping = false;
        } else {
            l_d = l_p - m_relLast;
        }
        m_relLast = l_p;
        if (!l_d.isNull())
            iml_mouse_motion(l_d.x(), l_d.y(), 0);
        if (qAbs(l_p.x() - l_c.x()) > width() / 4 || qAbs(l_p.y() - l_c.y()) > height() / 4)
            warpToMiddle(a_e->timestamp());
        return;
    }
    int x, y;
    if (toPicture(a_e->position(), x, y))
        iml_mouse(IML_MOUSE_MOVE, 0, x, y);
}

void ScreenWidget::wheelEvent(QWheelEvent *a_e)
{
    int x, y;
    if (!toPicture(a_e->position(), x, y))
        return;
    // as X does it: a notch up is button 4 pressed and released, down button 5
    m_wheel += a_e->angleDelta().y();
    while (m_wheel >= 120 || m_wheel <= -120) {
        int b = m_wheel > 0 ? 4 : 5;
        m_wheel += m_wheel > 0 ? -120 : 120;
        if (m_rel)
            iml_mouse_motion(0, 0, b == 4 ? 1 : -1);
        iml_mouse(IML_MOUSE_PRESS, b, x, y);
        iml_mouse(IML_MOUSE_RELEASE, b, x, y);
    }
    a_e->accept();
}
