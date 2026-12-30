package com.monthledger.month_ledger

import android.content.Context
import android.content.ContextWrapper
import android.database.sqlite.SQLiteDatabase
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class BudgetReportingTest {
    private fun isolated(): Context {
        val prefix = "reporting-qa-${UUID.randomUUID()}-"
        return object: ContextWrapper(InstrumentationRegistry.getInstrumentation().targetContext) {
            override fun getSharedPreferences(name: String, mode: Int) = super.getSharedPreferences(prefix+name,mode)
            override fun openOrCreateDatabase(name: String, mode: Int, factory: SQLiteDatabase.CursorFactory?) = super.openOrCreateDatabase(prefix+name,mode,factory)
        }
    }
    private fun fixture() = JSONObject("""{"version":2,"categories":[{"id":"income","name":"Income","income":true},{"id":"food","name":"Food","income":false}],"plans":{"2026-01":{"food":10000}},"entries":[{"id":"income","category":"income","date":"2026-01-05","cents":50000,"note":""},{"id":"expense","category":"food","date":"2026-01-06","cents":2500,"note":"QA ONLY"},{"id":"other","category":"food","date":"2026-02-03","cents":2000,"note":""}]}""")
    private fun save(c: Context, data: JSONObject) { assertTrue(c.getSharedPreferences("ledger",Context.MODE_PRIVATE).edit().putString("data",data.toString()).commit()) }
    private fun request(operation: String = "reports", checkpoint: String? = null) = JSONObject().put("requestVersion",1).put("requestId",UUID.randomUUID().toString()).put("sourceId","month_ledger").put("operation",operation).put("period",JSONObject().put("start","2026-01-01").put("endExclusive","2026-03-01").put("zoneId","America/Denver")).put("pageSize",2).apply { if(checkpoint!=null)put("afterRevision",checkpoint) }
    private fun collect(c: Context, q: JSONObject): Pair<List<JSONObject>,JSONObject> {
        val records=mutableListOf<JSONObject>();var last=JSONObject()
        do {
            last=BudgetReporting.request(c,q,"qa-owner")
            val page=last.getJSONArray("records");for(i in 0 until page.length()) records.add(page.getJSONObject(i))
            q.put("pageToken",last.opt("nextPageToken"))
        } while(!last.isNull("nextPageToken"))
        return records to last
    }
    @Test fun pagedHistoryCorrectedAndDeletedRecordsRetainStableIds() {
        val c=isolated();val data=fixture();save(c,data)
        val description=BudgetReporting.request(c,request("describe"),"qa-owner")
        assertEquals("2026-01-01",description.getJSONArray("availablePeriods").getJSONObject(0).getString("start"))
        val first=collect(c,request());assertEquals(5,first.first.size)
        assertEquals(5,first.first.map{it.getString("id")}.toSet().size)
        val month=first.first.single{it.getString("id")=="ml1:month:2026-01"}.getJSONObject("data")
        assertEquals(100.0,month.getDouble("budgeted"),0.0);assertEquals(25.0,month.getDouble("expenses"),0.0)
        assertEquals(75.0,month.getDouble("remaining"),0.0);assertEquals("On track",month.getString("status"))
        data.getJSONArray("entries").getJSONObject(1).put("cents",3500);save(c,data)
        val corrected=collect(c,request("changes",first.second.getString("checkpoint")))
        assertEquals(2,corrected.first.size)
        assertTrue(corrected.first.all{it.getLong("revision")>first.second.getString("checkpoint").toLong()})
        data.getJSONArray("entries").remove(1);save(c,data)
        val deleted=collect(c,request("changes",corrected.second.getString("checkpoint")))
        assertTrue(deleted.first.single{it.getString("id")=="ml1:transaction:expense"}.getBoolean("deleted"))
    }
    @Test fun frozenPagesAndRequestScopeAreValidated() {
        val c=isolated();val data=fixture();save(c,data)
        val q=request();val first=BudgetReporting.request(c,q,"qa-owner");assertFalse(first.isNull("nextPageToken"))
        q.put("pageToken",first.getString("nextPageToken"))
        try { BudgetReporting.request(c,q,"different-owner");fail("Wrong owner accepted") } catch (_:IllegalArgumentException) { }
        data.getJSONArray("entries").getJSONObject(1).put("cents",9999);save(c,data)
        val second=BudgetReporting.request(c,q,"qa-owner")
        assertEquals(first.getString("checkpoint"),second.getString("checkpoint"))
    }
    @Test fun sourceModelMissingPlanAndUnauthorizedCallersStayDistinct() {
        val c=isolated();val data=fixture().put("plans",JSONObject());save(c,data)
        val report=collect(c,request()).first.single{it.getString("id")=="ml1:month:2026-01"}.getJSONObject("data")
        assertEquals("Insufficient information",report.getString("status"));assertFalse(report.has("remaining"))
        try { BudgetGrant.authorize(c,android.os.Process.myUid());fail("Unapproved caller accepted") } catch (_:SecurityException) { }
        try { BudgetReporting.request(c,request().put("categories",JSONArray(listOf("work"))),"qa-owner");fail("Wrong category accepted") } catch (_:IllegalArgumentException) { }
    }
    @Test fun manualFileExportPreservesOriginalDataAndUsesCommonContract() {
        val c=isolated();val data=fixture();save(c,data)
        val before=c.getSharedPreferences("ledger",Context.MODE_PRIVATE).getString("data",null)
        val bundle=JSONObject(BudgetReporting.export(c,"2026-01-01","2026-03-01"))
        assertEquals(1,bundle.getInt("schemaVersion"));assertEquals(5,bundle.getJSONArray("records").length())
        assertEquals(1,bundle.getJSONArray("reports").length());assertEquals("complete",bundle.getJSONArray("coverage").getJSONObject(0).getString("state"))
        assertEquals(before,c.getSharedPreferences("ledger",Context.MODE_PRIVATE).getString("data",null))
        try { BudgetReporting.export(c,"2020-01-01","2026-01-01");fail("Unbounded export accepted") } catch(_:IllegalArgumentException) { }
    }
}
