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
    QRectF pictureRect() const;         // where the picture is drawn in the widget

signals:
    void keyCode(int a_code);           // a key for the machine
    void warmReset();                   // Ctrl-Alt-End
    void powerOff();                    // Ctrl-Alt-Q

protected:
    void paintEvent(QPaintEvent *) override;
    void keyPressEvent(QKeyEvent *a_e) override;
    void mousePressEvent(QMouseEvent *a_e) override;
    void mouseReleaseEvent(QMouseEvent *a_e) override;
    void mouseMoveEvent(QMouseEvent *a_e) override;
    void wheelEvent(QWheelEvent *a_e) override;
    bool focusNextPrevChild(bool) override { return false; }   // Tab is a key for the machine

private:
    bool toPicture(const QPointF &a_pos, int &a_x, int &a_y) const;
    static int buttonNumber(Qt::MouseButton a_b);

    QImage m_image;
    bool m_connected = false;
    bool m_smooth = false;
    int m_scale = 0;
    bool m_mouseHidden = false;
    int m_wheel = 0;    // the wheel's turn not yet sent (120 = one notch)
};

#endif // SCREENWIDGET_H
