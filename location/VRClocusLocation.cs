using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Windows.Devices.Geolocation;

namespace VRClocusLocation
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
                // Use the default encoding if stdout has no console.
            }
            try
            {
                return Run(args).GetAwaiter().GetResult();
            }
            catch (Exception ex)
            {
                return Fail("location_error", "读取位置时发生错误：" + ex.Message);
            }
        }

        private static async Task<int> Run(string[] args)
        {
            var timeoutSeconds = 20;
            for (var i = 0; i + 1 < args.Length; i++)
            {
                if (args[i] == "--timeout")
                {
                    int.TryParse(args[++i], out timeoutSeconds);
                }
            }
            if (timeoutSeconds < 5 || timeoutSeconds > 60)
            {
                timeoutSeconds = 20;
            }

            GeolocationAccessStatus access;
            try
            {
                access = await Geolocator.RequestAccessAsync();
            }
            catch (Exception ex)
            {
                return Fail(
                    "location_access_error",
                    "无法请求 Windows 位置权限：" + ex.Message +
                    " 请打开 Windows 设置 → 隐私和安全性 → 位置，开启位置服务并允许桌面应用访问位置。");
            }
            if (access != GeolocationAccessStatus.Allowed)
            {
                return Fail(
                    "location_access_denied",
                    "Windows 未允许访问位置。请打开 Windows 设置 → 隐私和安全性 → 位置，开启位置服务并允许桌面应用访问位置后再试。");
            }

            var locator = new Geolocator();
            try
            {
                locator.DesiredAccuracyInMeters = 25;
            }
            catch
            {
                // The default accuracy is fine if this device cannot honor it.
            }
            try
            {
                locator.ReportInterval = 1000;
            }
            catch
            {
                // The default report interval is fine on desktop devices.
            }

            Geoposition position;
            try
            {
                position = await locator.GetGeopositionAsync(
                    TimeSpan.FromMinutes(10),
                    TimeSpan.FromSeconds(timeoutSeconds));
            }
            catch (Exception ex)
            {
                return Fail(
                    "location_unavailable",
                    "Windows 无法获取当前位置：" + ex.Message +
                    " 请确认位置服务已开启，并且电脑有 Wi‑Fi 或网络定位可用。");
            }

            var coordinate = position.Coordinate;
            var point = coordinate.Point.Position;
            var result = new Dictionary<string, object>();
            result["ok"] = true;
            result["latitude"] = point.Latitude;
            result["longitude"] = point.Longitude;
            result["accuracyMeters"] = coordinate.Accuracy;
            if (!double.IsNaN(point.Altitude))
            {
                result["altitudeMeters"] = point.Altitude;
            }
            result["positionSource"] = coordinate.PositionSource.ToString();
            result["capturedAt"] = coordinate.Timestamp
                .ToString("o", CultureInfo.InvariantCulture);
            Console.WriteLine(new JavaScriptSerializer().Serialize(result));
            return 0;
        }

        private static int Fail(string code, string message)
        {
            var result = new Dictionary<string, object>();
            result["ok"] = false;
            result["code"] = code;
            result["error"] = message;
            try
            {
                Console.WriteLine(new JavaScriptSerializer().Serialize(result));
            }
            catch
            {
                // Nothing else can be done if the console is unavailable.
            }
            return 1;
        }
    }
}
