using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;

namespace LittleBloom.Tests.Integration;

/// <summary>
/// One signed-in device, sending the same JSON the Flutter app sends (api.md sections 4 and 5).
/// </summary>
public sealed class TestPhone
{
    public HttpClient Http { get; }
    public string DeviceId { get; }

    private TestPhone(HttpClient http, string deviceId)
    {
        Http = http;
        DeviceId = deviceId;
    }

    public static async Task<TestPhone> SignInAsync(DbApiFactory factory, string phone, string deviceName)
    {
        var http = factory.CreateClient();
        var deviceId = $"{deviceName}-{Guid.NewGuid():N}"[..20];

        var otp = await ReadAsync(await http.PostAsJsonAsync("/api/auth/otp/request", new { phone }));
        var session = await ReadAsync(await http.PostAsJsonAsync("/api/auth/otp/verify", new
        {
            otpRequestId = otp.GetProperty("otpRequestId").GetString(),
            code = "000000",
            deviceId,
        }));

        http.DefaultRequestHeaders.Authorization =
            new AuthenticationHeaderValue("Bearer", session.GetProperty("accessToken").GetString());
        return new TestPhone(http, deviceId);
    }

    /// <summary>A mother record as the app builds it.</summary>
    public object Mother(Guid id, int version, DateTime updatedAt, string address = "Field Road", string area = "glg-east",
        bool deleted = false, int age = 27) => new
    {
        id,
        version,
        updatedAt,
        deviceId = DeviceId,
        deleted,
        fullName = "Test Mother",
        phone = PhoneFor(id), // same record → same number on every device, like a real mother
        age,
        address,
        areaId = area,
        isPregnant = false,
    };

    /// <summary>A made-up number that stays the same for one record id.</summary>
    private static string PhoneFor(Guid id) =>
        "+9479" + (BitConverter.ToUInt32(id.ToByteArray(), 0) % 10_000_000).ToString("D7");

    public static object Change(Guid recordId, object data, int baseVersion, string[] changedFields,
        Guid? operationId = null, string op = "upsert", string entity = "mother") => new
    {
        operationId = operationId ?? Guid.NewGuid(),
        entity,
        op,
        recordId,
        baseVersion,
        changedFields,
        data,
    };

    /// <summary>Push one change; returns its result object ({ status, newVersion, ... }).</summary>
    public async Task<JsonElement> PushOneAsync(string strategy, object change)
    {
        var body = await ReadAsync(await Http.PostAsJsonAsync("/api/sync/push",
            new { deviceId = DeviceId, strategy, changes = new[] { change } }));
        return body.GetProperty("results")[0];
    }

    public async Task<JsonElement> PullAsync(long since = 0, int limit = 500) =>
        await ReadAsync(await Http.GetAsync($"/api/sync/pull?since={since}&limit={limit}"));

    public static JsonElement? Find(JsonElement pull, Guid id)
    {
        foreach (var change in pull.GetProperty("changes").EnumerateArray())
        {
            var record = change.GetProperty("record");
            if (record.GetProperty("id").GetGuid() == id) return record;
        }
        return null;
    }

    public static async Task<JsonElement> ReadAsync(HttpResponseMessage response)
    {
        var text = await response.Content.ReadAsStringAsync();
        if (!response.IsSuccessStatusCode)
            throw new Xunit.Sdk.XunitException($"HTTP {(int)response.StatusCode}: {text}");
        return JsonDocument.Parse(text).RootElement.Clone();
    }
}
