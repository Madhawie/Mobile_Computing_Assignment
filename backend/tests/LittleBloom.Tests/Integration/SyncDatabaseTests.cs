using System.Net.Http.Json;
using LittleBloom.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace LittleBloom.Tests.Integration;

/// <summary>
/// End-to-end checks of the sync claims the experiments rely on, against real SQL Server
/// (transactions, the ChangeSeq sequence, the Version concurrency check). Two "devices" of the same
/// PHM: A in the field, B at the clinic. Each test uses fresh record ids, so tests do not affect each other.
/// </summary>
public class SyncDatabaseTests : IClassFixture<DbApiFactory>
{
    private const string PhmEast = "+94700000002";
    private const string PhmWest = "+94700000003";
    private const string Admin = "+94700000001";

    private readonly DbApiFactory _factory;

    public SyncDatabaseTests(DbApiFactory factory) => _factory = factory;

    private static DateTime Minutes(int ago) => DateTime.UtcNow.AddMinutes(-ago);

    [DbFact]
    public async Task E4_retried_change_is_answered_as_duplicate_and_saved_once()
    {
        var a = await TestPhone.SignInAsync(_factory, PhmEast, "field");
        var id = Guid.NewGuid();
        var change = TestPhone.Change(id, a.Mother(id, 1, Minutes(5)), 0, [], operationId: Guid.NewGuid());

        var first = await a.PushOneAsync("S3", change);
        var retry = await a.PushOneAsync("S3", change); // same operationId: the answer was "lost", the phone retries

        Assert.Equal("applied", first.GetProperty("status").GetString());
        Assert.Equal("duplicate", retry.GetProperty("status").GetString());
        Assert.Equal(1, retry.GetProperty("newVersion").GetInt32());

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        Assert.Equal(1, await db.Mothers.CountAsync(m => m.Id == id));
        Assert.Equal(1, await db.RecordHistory.CountAsync(h => h.RecordId == id)); // saved once, not twice
    }

    [DbFact]
    public async Task E5_S2_same_field_edits_lose_the_first_update_silently()
    {
        var a = await TestPhone.SignInAsync(_factory, PhmEast, "field");
        var b = await TestPhone.SignInAsync(_factory, PhmEast, "clinic");
        var id = Guid.NewGuid();
        await a.PushOneAsync("S2", TestPhone.Change(id, a.Mother(id, 1, Minutes(10)), 0, []));

        await b.PushOneAsync("S2", TestPhone.Change(id, b.Mother(id, 2, Minutes(5), "Clinic Road"), 1, ["address"]));
        var last = await a.PushOneAsync("S2", TestPhone.Change(id, a.Mother(id, 2, Minutes(1), "Field Road 2"), 1, ["address"]));

        Assert.Equal("applied", last.GetProperty("status").GetString()); // no conflict reported
        var record = TestPhone.Find(await b.PullAsync(), id)!.Value;
        Assert.Equal("Field Road 2", record.GetProperty("address").GetString()); // the clinic's edit is gone

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        Assert.Equal(0, await db.Conflicts.CountAsync(c => c.RecordId == id));
    }

    [DbFact]
    public async Task E5_S3_same_field_edits_are_flagged_and_the_lost_value_is_kept()
    {
        var a = await TestPhone.SignInAsync(_factory, PhmEast, "field");
        var b = await TestPhone.SignInAsync(_factory, PhmEast, "clinic");
        var id = Guid.NewGuid();
        await a.PushOneAsync("S3", TestPhone.Change(id, a.Mother(id, 1, Minutes(10)), 0, []));

        await b.PushOneAsync("S3", TestPhone.Change(id, b.Mother(id, 2, Minutes(5), "Clinic Road"), 1, ["address"]));
        var r = await a.PushOneAsync("S3", TestPhone.Change(id, a.Mother(id, 2, Minutes(1), "Field Road 2"), 1, ["address"]));

        Assert.Equal("conflictFlagged", r.GetProperty("status").GetString());
        Assert.Equal("Field Road 2", r.GetProperty("record").GetProperty("address").GetString()); // newest kept

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var conflict = await db.Conflicts.SingleAsync(c => c.RecordId == id);
        Assert.Contains("Clinic Road", conflict.FieldsJson); // the other edit is not lost
    }

    [DbFact]
    public async Task E5_S3_different_fields_are_merged_without_a_conflict()
    {
        var a = await TestPhone.SignInAsync(_factory, PhmEast, "field");
        var b = await TestPhone.SignInAsync(_factory, PhmEast, "clinic");
        var id = Guid.NewGuid();
        await a.PushOneAsync("S3", TestPhone.Change(id, a.Mother(id, 1, Minutes(10)), 0, []));

        await b.PushOneAsync("S3", TestPhone.Change(id, b.Mother(id, 2, Minutes(5), "Clinic Road"), 1, ["address"]));
        // A still has the old address (v1) and only changes the age.
        var r = await a.PushOneAsync("S3", TestPhone.Change(id, a.Mother(id, 2, Minutes(1), age: 28), 1, ["age"]));

        Assert.Equal("conflictMerged", r.GetProperty("status").GetString());
        var merged = r.GetProperty("record");
        Assert.Equal(28, merged.GetProperty("age").GetInt32());
        Assert.Equal("Clinic Road", merged.GetProperty("address").GetString());
    }

    [DbFact]
    public async Task Pull_returns_tombstones_and_times_in_utc_with_z()
    {
        var a = await TestPhone.SignInAsync(_factory, PhmEast, "field");
        var b = await TestPhone.SignInAsync(_factory, PhmEast, "clinic");
        var id = Guid.NewGuid();
        await a.PushOneAsync("S3", TestPhone.Change(id, a.Mother(id, 1, Minutes(10)), 0, []));
        var before = await b.PullAsync();
        var cursor = before.GetProperty("cursor").GetInt64();

        await a.PushOneAsync("S3", TestPhone.Change(id, a.Mother(id, 2, Minutes(1), deleted: true), 1, [], op: "delete"));
        var after = await b.PullAsync(cursor);

        var tombstone = TestPhone.Find(after, id)!.Value;
        Assert.True(tombstone.GetProperty("deleted").GetBoolean());
        Assert.EndsWith("Z", tombstone.GetProperty("updatedAt").GetString()); // UtcDateTimeConverter
        Assert.True(after.GetProperty("cursor").GetInt64() > cursor);
    }

    [DbFact]
    public async Task Phm_cannot_push_into_or_see_another_area()
    {
        var east = await TestPhone.SignInAsync(_factory, PhmEast, "east");
        var west = await TestPhone.SignInAsync(_factory, PhmWest, "west");
        var westId = Guid.NewGuid();

        var r = await east.PushOneAsync("S3", TestPhone.Change(westId, east.Mother(westId, 1, Minutes(1), area: "glg-west"), 0, []));
        Assert.Equal("OUT_OF_AREA", r.GetProperty("error").GetProperty("code").GetString());

        var ownId = Guid.NewGuid();
        await west.PushOneAsync("S3", TestPhone.Change(ownId, west.Mother(ownId, 1, Minutes(1), area: "glg-west"), 0, []));
        Assert.Null(TestPhone.Find(await east.PullAsync(), ownId)); // east never receives west's records
        Assert.NotNull(TestPhone.Find(await west.PullAsync(), ownId));
    }

    [DbFact]
    public async Task Seed_inserts_records_with_unique_increasing_change_numbers()
    {
        var admin = await TestPhone.SignInAsync(_factory, Admin, "admin");
        var seeded = await TestPhone.ReadAsync(await admin.Http.PostAsJsonAsync("/api/experiments/seed",
            new { mothers = 5, areaId = "glg-north", seed = 7 }));

        Assert.Equal(5, seeded.GetProperty("mothers").GetInt32());
        var first = seeded.GetProperty("firstChangeSeq").GetInt64();
        var last = seeded.GetProperty("lastChangeSeq").GetInt64();

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var seqs = await db.Mothers.Where(m => m.ScopeAreaId == "glg-north").Select(m => m.ChangeSeq)
            .Concat(db.Children.Where(c => c.ScopeAreaId == "glg-north").Select(c => c.ChangeSeq))
            .Concat(db.MaternalVisits.Where(v => v.ScopeAreaId == "glg-north").Select(v => v.ChangeSeq))
            .Concat(db.GrowthMeasurements.Where(g => g.ScopeAreaId == "glg-north").Select(g => g.ChangeSeq))
            .Concat(db.Vaccinations.Where(v => v.ScopeAreaId == "glg-north").Select(v => v.ChangeSeq))
            .ToListAsync();

        Assert.Equal(last - first + 1, seqs.Count);         // one number per record
        Assert.Equal(seqs.Count, seqs.Distinct().Count());  // no number used twice
        Assert.All(seqs, s => Assert.InRange(s, first, last));
    }
}
