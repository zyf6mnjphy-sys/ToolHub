using System;
using System.Drawing;
using System.Drawing.Drawing2D;

// A 30-unit grid keeps the pictograms and the corner curvature proportional at any DPI.
internal static class ToolGlyph
{
    static GraphicsPath Box(float x, float y, float w, float h, float r)
    {
        var path = new GraphicsPath();
        float d = r * 2;
        path.AddArc(x, y, d, d, 180, 90);
        path.AddArc(x + w - d, y, d, d, 270, 90);
        path.AddArc(x + w - d, y + h - d, d, d, 0, 90);
        path.AddArc(x, y + h - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }

    static void Plate(Graphics g, int light, int deep)
    {
        using (var shape = Box(.4f, .4f, 29.2f, 29.2f, 7.7f))
        using (var fill = new LinearGradientBrush(new PointF(10, -1), new PointF(20, 31),
            Color.FromArgb(unchecked((int)0xff000000) | light), Color.FromArgb(unchecked((int)0xff000000) | deep)))
        using (var rim = new LinearGradientBrush(new PointF(0, -1), new PointF(0, 31),
            Color.FromArgb(110, Color.White), Color.FromArgb(19, Color.White)))
        using (var edge = new Pen(rim, .8f))
        {
            g.FillPath(fill, shape);
            g.DrawPath(edge, shape);
        }
    }

    static void Stroke(Graphics g, Pen p, params float[] xy)
    {
        PointF[] points = new PointF[xy.Length / 2];
        for (int i = 0; i < points.Length; i++) points[i] = new PointF(xy[2*i], xy[2*i + 1]);
        g.DrawLines(p, points);
    }

    internal static void Draw(Graphics g, string name, int x, int y, int size)
    {
        if (size <= 0) return;
        var state = g.Save();
        try
        {
            g.TranslateTransform(x, y);
            g.ScaleTransform(size / 30f, size / 30f);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            using (var p = new Pen(Color.White, 1.85f) {
                StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round
            })
            {
                switch (name)
                {
                    case "SwiftDown":
                        Plate(g, 0x59B9FF, 0x1567ED);
                        g.DrawEllipse(p, 6, 6, 18, 18);
                        g.DrawLine(p, 15, 10.3f, 15, 19.3f);
                        Stroke(g, p, 11.2f, 15.7f, 15, 19.5f, 18.8f, 15.7f);
                        break;

                    case "ToolHub":
                        Plate(g,0x52BAFF,0x2053DC);
                        for (int i=0;i<4;i++)
                            using (var tile=Box(6.6f+i%2*9.8f,6.6f+i/2*9.8f,7,7,1.9f))
                                g.DrawPath(p,tile);
                        break;

                    case "SmoothDisplay":
                        Plate(g, 0x9996FF, 0x5149DC);
                        using (var frame = Box(5.5f, 7.5f, 19, 12.5f, 2.2f)) g.DrawPath(p, frame);
                        g.DrawLine(p, 15, 20, 15, 23);
                        g.DrawLine(p, 11, 23, 19, 23);
                        break;

                    case "QuickSnip":
                        Plate(g, 0x49DBBD, 0x009486);
                        g.DrawEllipse(p, 6, 6.7f, 6.4f, 6.4f);
                        g.DrawEllipse(p, 6, 16.9f, 6.4f, 6.4f);
                        g.DrawLine(p, 11.7f, 11.9f, 23.5f, 21.3f);
                        g.DrawLine(p, 11.7f, 18.1f, 23.5f, 8.7f);
                        break;

                    case "SwiftLogi":
                        Plate(g, 0xC98CFF, 0x8B3FCE);
                        p.Width = 1.7f;
                        using (var keyboard = Box(5, 8.5f, 20, 13, 2.1f)) g.DrawPath(p, keyboard);
                        for (int i = 0; i < 5; i++)
                            g.FillEllipse(Brushes.White, 7.8f + i * 3.15f, 11.1f, 1.8f, 1.8f);
                        for (int i = 0; i < 4; i++)
                            g.FillEllipse(Brushes.White, 9.375f + i * 3.15f, 14.15f, 1.8f, 1.8f);
                        g.DrawLine(p, 11, 18.3f, 19, 18.3f);
                        break;

                    case "SwiftGlint":
                        Plate(g, 0xFFBD51, 0xED731E);
                        using (var book = new GraphicsPath())
                        {
                            book.AddArc(7.5f, 6, 5, 5, 180, 90);
                            book.AddLine(10, 6, 22.5f, 6);
                            book.AddLine(22.5f, 6, 22.5f, 24);
                            book.AddArc(7.5f, 19, 5, 5, 90, 180);
                            book.AddLine(10, 19, 22.5f, 19);
                            g.DrawPath(p, book);
                        }
                        g.DrawLine(p, 7.5f, 8.5f, 7.5f, 21.5f);
                        g.DrawLine(p, 12, 10.5f, 18, 10.5f);
                        g.DrawLine(p, 12, 14, 16, 14);
                        break;

                    case "SwiftTick":
                        Plate(g, 0x75DE92, 0x13A35B);
                        using (var box = Box(6.6f, 6.6f, 16.8f, 16.8f, 4.5f)) g.DrawPath(p, box);
                        p.Width = 2.2f;
                        Stroke(g, p, 10.7f, 15, 13.7f, 18, 19.4f, 11.9f);
                        break;

                    case "SwiftSync":
                        Plate(g, 0x59CADB, 0x2872BF);
                        g.DrawArc(p, 6.6f, 6.6f, 16.8f, 16.8f, 196, 137);
                        g.DrawArc(p, 6.6f, 6.6f, 16.8f, 16.8f, 16, 137);
                        Stroke(g, p, 22.8f, 6.9f, 22.8f, 11.7f, 18, 11.7f);
                        Stroke(g, p, 7.2f, 23.1f, 7.2f, 18.3f, 12, 18.3f);
                        break;

                    case "SwiftTune":
                        Plate(g, 0xFF788B, 0xE62757);
                        g.FillEllipse(Brushes.White, 6.3f, 19.3f, 6.4f, 5);
                        g.FillEllipse(Brushes.White, 16.5f, 17.1f, 6.4f, 5);
                        Stroke(g, p, 11.8f, 21.3f, 11.8f, 8.8f, 22, 6.6f, 22, 19.2f);
                        g.DrawLine(p, 11.8f, 9.7f, 22, 7.5f);
                        g.DrawLine(p, 11.8f, 10.7f, 22, 8.5f);
                        break;

                    case "SwiftHUD":
                        Plate(g, 0x7898C3, 0x3B5279);
                        g.DrawArc(p, 5.8f, 7.5f, 18.4f, 18.4f, 155, 230);
                        g.DrawLine(p, 15, 11, 15, 12);
                        g.DrawLine(p, 9.9f, 13, 10.6f, 13.7f);
                        g.DrawLine(p, 15, 18.3f, 20.2f, 12.4f);
                        g.FillEllipse(Brushes.White, 13, 16.3f, 4, 4);
                        break;
                }
            }
        }
        finally { g.Restore(state); }
    }
}
