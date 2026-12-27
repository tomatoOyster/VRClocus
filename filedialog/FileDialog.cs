using System;
using System.Text;
using System.Windows.Forms;

namespace VRClocusFileDialog
{
    internal static class Program
    {
        [STAThread]
        private static int Main(string[] args)
        {
            try
            {
                Console.OutputEncoding = Encoding.UTF8;
            }
            catch
            {
                // stdout may have no console when launched from a GUI app.
            }

            var mode = "open";
            var title = "选择文件";
            var filter = "VRClocus 设置备份 (*.json)|*.json|所有文件 (*.*)|*.*";
            var name = "";
            for (var i = 0; i + 1 < args.Length; i++)
            {
                switch (args[i])
                {
                    case "--mode":
                        mode = args[++i];
                        break;
                    case "--title":
                        title = args[++i];
                        break;
                    case "--filter":
                        filter = args[++i];
                        break;
                    case "--name":
                        name = args[++i];
                        break;
                }
            }

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            using (FileDialog dialog = mode == "save"
                ? (FileDialog)new SaveFileDialog()
                : new OpenFileDialog())
            {
                dialog.Title = title;
                dialog.Filter = filter;
                dialog.FilterIndex = 1;
                var save = dialog as SaveFileDialog;
                if (save != null)
                {
                    save.OverwritePrompt = true;
                    save.AddExtension = true;
                    save.DefaultExt = "json";
                    save.FileName = name;
                }
                var open = dialog as OpenFileDialog;
                if (open != null)
                {
                    open.CheckFileExists = true;
                    open.Multiselect = false;
                    if (name.Length > 0)
                    {
                        open.FileName = name;
                    }
                }
                if (dialog.ShowDialog() == DialogResult.OK)
                {
                    Console.WriteLine(dialog.FileName);
                }
            }
            return 0;
        }
    }
}
