using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace VRClocusFloat
{
    internal static class Program
    {
        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        [STAThread]
        private static void Main(string[] args)
        {
            var port = 0;
            var parentPid = 0;
            var token = "";
            for (var i = 0; i + 1 < args.Length; i++)
            {
                switch (args[i])
                {
                    case "--port":
                        int.TryParse(args[++i], out port);
                        break;
                    case "--token":
                        token = args[++i];
                        break;
                    case "--parent":
                        int.TryParse(args[++i], out parentPid);
                        break;
                }
            }
            if (port <= 0 || token.Length == 0)
            {
                return;
            }
            try
            {
                SetProcessDPIAware();
            }
            catch
            {
                // Older Windows versions use the default DPI handling.
            }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new CardForm(port, token, parentPid));
        }
    }

    internal sealed class CardForm : Form
    {
        [DllImport("user32.dll")]
        private static extern bool ReleaseCapture();
        [DllImport("user32.dll")]
        private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, string lParam);
        [DllImport("user32.dll")]
        private static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
        [DllImport("user32.dll")]
        private static extern bool SetForegroundWindow(IntPtr hWnd);

        private static readonly Color Ink = Color.FromArgb(24, 32, 51);
        private static readonly Color Muted = Color.FromArgb(102, 112, 133);
        private static readonly Color Accent = Color.FromArgb(79, 70, 229);
        private static readonly Color Border = Color.FromArgb(228, 231, 236);
        private static readonly Color Soft = Color.FromArgb(248, 249, 252);
        private static readonly Color Danger = Color.FromArgb(217, 45, 32);
        private static readonly Color Success = Color.FromArgb(21, 128, 61);

        private readonly int _port;
        private readonly string _token;
        private readonly int _parentPid;
        private readonly float _scale;
        private readonly JavaScriptSerializer _json = new JavaScriptSerializer();
        private readonly TextBox _input = new TextBox();
        private readonly Button _translateOnly = new Button();
        private readonly Button _translateSend = new Button();
        private readonly Label _title = new Label();
        private readonly Label _status = new Label();
        private readonly Timer _parentTimer = new Timer();
        private bool _busy;

        public CardForm(int port, string token, int parentPid)
        {
            _port = port;
            _token = token;
            _parentPid = parentPid;

            AutoScaleMode = AutoScaleMode.None;
            Text = "VRClocus 翻译";
            FormBorderStyle = FormBorderStyle.None;
            TopMost = true;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.White;
            Font = new Font("Microsoft YaHei UI", 9F);
            DoubleBuffered = true;
            using (var graphics = CreateGraphics())
            {
                _scale = graphics.DpiX / 96F;
            }
            ClientSize = ScaledSize(350, 188);

            var work = Screen.PrimaryScreen.WorkingArea;
            Location = new Point(work.Right - Width - Px(24), work.Bottom - Height - Px(24));

            BuildControls();

            MouseDown += DragMouseDown;
            _title.MouseDown += DragMouseDown;
            _status.MouseDown += DragMouseDown;
            Resize += (s, e) => ApplyRoundedRegion();
            ApplyRoundedRegion();

            if (_parentPid > 0)
            {
                _parentTimer.Interval = 1500;
                _parentTimer.Tick += (s, e) =>
                {
                    try
                    {
                        var parent = Process.GetProcessById(_parentPid);
                        if (parent.HasExited)
                        {
                            Close();
                        }
                    }
                    catch
                    {
                        Close();
                    }
                };
                _parentTimer.Start();
            }
        }

        private int Px(float value)
        {
            return (int)Math.Round(value * _scale);
        }

        private Point Pt(float x, float y)
        {
            return new Point(Px(x), Px(y));
        }

        private Size ScaledSize(float width, float height)
        {
            return new Size(Px(width), Px(height));
        }

        private Font UiFont(float size, FontStyle style = FontStyle.Regular)
        {
            return new Font("Microsoft YaHei UI", size, style);
        }

        protected override CreateParams CreateParams
        {
            get
            {
                var cp = base.CreateParams;
                cp.ClassStyle |= 0x20000;
                return cp;
            }
        }

        private void BuildControls()
        {
            _title.AutoSize = true;
            _title.Text = "VRClocus 翻译";
            _title.Font = UiFont(10.5F, FontStyle.Bold);
            _title.ForeColor = Ink;
            _title.Location = Pt(16, 12);
            _title.BackColor = Color.White;
            Controls.Add(_title);

            var settings = MakeLinkButton("设置", Pt(248, 9), ScaledSize(44, 24));
            settings.Click += (s, e) => ShowMainWindow();
            Controls.Add(settings);

            var close = MakeLinkButton("×", Pt(300, 7), ScaledSize(34, 26));
            close.Font = UiFont(13F);
            close.ForeColor = Muted;
            close.Click += (s, e) => Close();
            Controls.Add(close);

            _input.Multiline = true;
            _input.ScrollBars = ScrollBars.Vertical;
            _input.BorderStyle = BorderStyle.FixedSingle;
            _input.BackColor = Soft;
            _input.ForeColor = Ink;
            _input.Font = UiFont(9.5F);
            _input.MaxLength = 1000;
            _input.Location = Pt(16, 44);
            _input.Size = ScaledSize(318, 60);
            _input.HandleCreated += (s, e) =>
            {
                try
                {
                    SendMessage(_input.Handle, 0x1501, (IntPtr)1, "输入中文内容...");
                }
                catch
                {
                    // The cue banner is optional.
                }
            };
            Controls.Add(_input);

            _translateOnly.Text = "仅翻译";
            StyleSecondaryButton(_translateOnly, Pt(16, 114), ScaledSize(82, 30));
            _translateOnly.Click += async (s, e) => await RunTranslation(false);
            Controls.Add(_translateOnly);

            _translateSend.Text = "翻译并发送";
            _translateSend.FlatStyle = FlatStyle.Flat;
            _translateSend.FlatAppearance.BorderSize = 0;
            _translateSend.BackColor = Accent;
            _translateSend.ForeColor = Color.White;
            _translateSend.Font = UiFont(9.5F, FontStyle.Bold);
            _translateSend.Location = Pt(106, 112);
            _translateSend.Size = ScaledSize(228, 33);
            _translateSend.Cursor = Cursors.Hand;
            _translateSend.Click += async (s, e) => await RunTranslation(true);
            Controls.Add(_translateSend);

            _status.AutoSize = false;
            _status.AutoEllipsis = true;
            _status.Text = "拖动标题或空白处移动，始终置顶。";
            _status.ForeColor = Muted;
            _status.Font = UiFont(8.5F);
            _status.Location = Pt(16, 152);
            _status.Size = ScaledSize(318, 24);
            Controls.Add(_status);
        }

        private Button MakeLinkButton(string text, Point location, Size size)
        {
            var button = new Button();
            button.Text = text;
            button.FlatStyle = FlatStyle.Flat;
            button.FlatAppearance.BorderSize = 0;
            button.BackColor = Color.White;
            button.ForeColor = Accent;
            button.Font = UiFont(8.5F);
            button.Location = location;
            button.Size = size;
            button.TabStop = false;
            button.Cursor = Cursors.Hand;
            return button;
        }

        private void StyleSecondaryButton(Button button, Point location, Size size)
        {
            button.FlatStyle = FlatStyle.Flat;
            button.FlatAppearance.BorderSize = 1;
            button.FlatAppearance.BorderColor = Border;
            button.BackColor = Color.White;
            button.ForeColor = Ink;
            button.Font = UiFont(8.5F);
            button.Location = location;
            button.Size = size;
            button.Cursor = Cursors.Hand;
        }

        private void DragMouseDown(object sender, MouseEventArgs e)
        {
            if (e.Button == MouseButtons.Left)
            {
                ReleaseCapture();
                SendMessage(Handle, 0xA1, (IntPtr)0x2, IntPtr.Zero);
            }
        }

        private void ShowMainWindow()
        {
            if (_parentPid <= 0)
            {
                return;
            }
            try
            {
                var parent = Process.GetProcessById(_parentPid);
                var handle = parent.MainWindowHandle;
                if (handle != IntPtr.Zero)
                {
                    ShowWindowAsync(handle, 9);
                    SetForegroundWindow(handle);
                }
                else
                {
                    SetStatus("请切换到 VRClocus 主界面修改设置。", true);
                }
            }
            catch
            {
                SetStatus("VRClocus 主界面不可用。", true);
            }
        }

        private void ApplyRoundedRegion()
        {
            using (var path = RoundedRect(new Rectangle(0, 0, Width, Height), Px(16)))
            {
                Region = new Region(path);
            }
        }

        private static GraphicsPath RoundedRect(Rectangle bounds, int radius)
        {
            var path = new GraphicsPath();
            var d = radius * 2;
            path.AddArc(bounds.X, bounds.Y, d, d, 180, 90);
            path.AddArc(bounds.Right - d, bounds.Y, d, d, 270, 90);
            path.AddArc(bounds.Right - d, bounds.Bottom - d, d, d, 0, 90);
            path.AddArc(bounds.X, bounds.Bottom - d, d, d, 90, 90);
            path.CloseFigure();
            return path;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (var pen = new Pen(Border, Math.Max(1F, _scale)))
            using (var path = RoundedRect(new Rectangle(0, 0, Width - 1, Height - 1), Px(16)))
            {
                e.Graphics.DrawPath(pen, path);
            }
        }

        private void SetBusy(bool busy)
        {
            _busy = busy;
            _input.Enabled = !busy;
            _translateOnly.Enabled = !busy;
            _translateSend.Enabled = !busy;
        }

        private void SetStatus(string text, bool error)
        {
            _status.ForeColor = error ? Danger : Muted;
            _status.Text = text;
        }

        private async Task RunTranslation(bool sendAfter)
        {
            if (_busy)
            {
                return;
            }
            var text = _input.Text.Trim();
            if (text.Length == 0)
            {
                SetStatus("请输入要翻译的内容。", true);
                return;
            }
            SetBusy(true);
            SetStatus("正在翻译...", false);
            try
            {
                var payload = new Dictionary<string, object>();
                payload["text"] = text;
                var translated = await Task.Run(() => Post("/translate", payload));
                if (!translated.ok)
                {
                    SetStatus(translated.error ?? "翻译失败。", true);
                    return;
                }
                var translation = translated.translation ?? "";
                if (sendAfter)
                {
                    SetStatus("正在发送到 VRChat...", false);
                    var sendPayload = new Dictionary<string, object>();
                    sendPayload["text"] = translation;
                    var sent = await Task.Run(() => Post("/send", sendPayload));
                    if (!sent.ok)
                    {
                        SetStatus(sent.error ?? "发送失败。", true);
                        return;
                    }
                    _status.ForeColor = Success;
                    _status.Text = "已翻译并发送到 VRChat。";
                }
                else
                {
                    _status.ForeColor = Success;
                    _status.Text = "译文：" + translation.Replace("\r", " ").Replace("\n", " ");
                }
            }
            catch (Exception ex)
            {
                SetStatus(ex.Message, true);
            }
            finally
            {
                SetBusy(false);
            }
        }

        private sealed class BridgeResult
        {
            public bool ok;
            public string translation;
            public string error;
        }

        private BridgeResult Post(string path, Dictionary<string, object> payload)
        {
            try
            {
                var request = (HttpWebRequest)WebRequest.Create(
                    "http://127.0.0.1:" + _port + path);
                request.Method = "POST";
                request.ContentType = "application/json; charset=utf-8";
                request.Timeout = 30000;
                request.ReadWriteTimeout = 30000;
                request.Proxy = null;
                request.Headers.Add("X-VRCLocus-Token", _token);
                var body = Encoding.UTF8.GetBytes(_json.Serialize(payload));
                using (var stream = request.GetRequestStream())
                {
                    stream.Write(body, 0, body.Length);
                }
                string responseText;
                try
                {
                    using (var response = (HttpWebResponse)request.GetResponse())
                    using (var reader = new StreamReader(response.GetResponseStream(), Encoding.UTF8))
                    {
                        responseText = reader.ReadToEnd();
                    }
                }
                catch (WebException ex)
                {
                    var errorResponse = ex.Response as HttpWebResponse;
                    if (errorResponse != null)
                    {
                        using (var reader = new StreamReader(errorResponse.GetResponseStream(), Encoding.UTF8))
                        {
                            responseText = reader.ReadToEnd();
                        }
                    }
                    else
                    {
                        return new BridgeResult { ok = false, error = "无法连接 VRClocus 主程序：" + ex.Message };
                    }
                }
                var data = _json.Deserialize<Dictionary<string, object>>(responseText);
                var result = new BridgeResult();
                result.ok = data.ContainsKey("ok") && data["ok"] is bool && (bool)data["ok"];
                result.translation = data.ContainsKey("translation") && data["translation"] != null
                    ? data["translation"].ToString() : null;
                result.error = data.ContainsKey("error") && data["error"] != null
                    ? data["error"].ToString() : null;
                if (!result.ok && string.IsNullOrEmpty(result.error))
                {
                    result.error = "翻译服务返回了错误。";
                }
                return result;
            }
            catch (Exception ex)
            {
                return new BridgeResult { ok = false, error = ex.Message };
            }
        }

        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            _parentTimer.Stop();
            _parentTimer.Dispose();
            base.OnFormClosed(e);
        }
    }
}
