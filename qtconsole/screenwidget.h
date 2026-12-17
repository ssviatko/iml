// The machine's screen: the 960 x 544 picture scaled to fit the widget, keeping its shape
// (any scale, not only whole numbers), with black bars where the window's shape differs.
// It takes the keyboard and the mouse for the machine.
#ifndef SCREENWIDGET_H
#define SCREENWIDGET_H

#include <QImage>
#include <QWidget>

class ScreenWidget : public QWidget
{
    Q_OBJECT
public:
    explicit ScreenWidget(QWidget *a_parent = nullptr);

    QImage &image() { return m_image; }
    void clear();                       // a black picture
    void setConnected(bool a_on);       // off: the hint is drawn, the input goes nowhere
    // the size: 0 fits the picture to the widget (any scale, bars to keep its shape), 1-4
    // that many screen pixels a machine pixel (the largest that fits when it doesn't)
    void setScale(int a_scale);
    int scale() const { return m_scale; }
    void setSmooth(bool a_on);          // smooth (filtered) scaling instead of sharp pixels
    bool smooth() const { return m_smooth; }
    void setMouseHidden(bool a_hidden); // the program draws its own pointer
    void setRelative(bool a_on);        // relative mouse mode (IO_MOUSE_REL): grabbed and hidden
    QRectF pictureRect() const;         // where the picture is drawn in the widget

signals:
    void keyCode(int a_code);           // a key for the machine
    void warmReset();                   // Ctrl-Alt-End
    void powerOff();                    // Ctrl-Alt-Q

protected:
    void paintEvent(QPaintEvent *) override;
    void keyPressEvent(QKeyEvent *a_e) override;
    void keyReleaseEvent(QKeyEvent *a_e) override;
    void focusOutEvent(QFocusEvent *a_e) override;
    void mousePressEvent(QMouseEvent *a_e) override;
    void mouseReleaseEvent(QMouseEvent *a_e) override;
    void mouseMoveEvent(QMouseEvent *a_e) override;
    void wheelEvent(QWheelEvent *a_e) override;
    bool focusNextPrevChild(bool) override { return false; }   // Tab is a key for the machine

private:
    void warpToMiddle(quint64 a_time);
    bool toPicture(const QPointF &a_pos, int &a_x, int &a_y) const;
    static int buttonNumber(Qt::MouseButton a_b);

    QImage m_image;
    bool m_connected = false;
    bool m_smooth = false;
    int m_scale = 0;
    bool m_mouseHidden = false;
    int m_wheel = 0;    // the wheel's turn not yet sent (120 = one notch)
    bool m_rel = false; // relative mouse mode
    QPoint m_relLast;   // where the pointer was last, in it
    bool m_relWarping = false;  // put back in the middle, no move from after it seen yet
    QPoint m_relPre;    // while warping: the last move from before the warp
    quint64 m_relSince = 0;     // when the warp was sent (the events' time, ms)
};

#endif // SCREENWIDGET_H
