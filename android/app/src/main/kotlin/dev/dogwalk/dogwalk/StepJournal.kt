package dev.dogwalk.dogwalk

import android.content.Context
import android.os.Bundle
import android.provider.Settings

/** Hardware observation cache, not a second walk database. Only :widget_reader uses it.
 * Drift alone commits authoritative walk totals to dogwalk.sqlite.
 */
object StepJournal {
    private fun prefs(context: Context) = context.getSharedPreferences("step_observations", Context.MODE_PRIVATE)
    @Synchronized fun attach(context: Context, state: WidgetState) {
        val p = prefs(context)
        val boot = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1)
        val same = p.getString("walk", null) == state.id && p.getString("token", null) == state.token
        if (!same) {
            p.edit().clear().putString("walk", state.id).putString("token", state.token)
                .putLong("count", state.steps ?: -1).putLong("last", -1).putInt("boot", boot)
                .putBoolean("partial", state.stepsPartial).commit()
        } else if (p.getInt("boot", -2) != boot) {
            p.edit().putInt("boot", boot).putLong("last", -1).putBoolean("partial", true).commit()
        }
    }
    @Synchronized fun observe(context: Context, total: Long) {
        val p = prefs(context)
        val previous = p.getLong("last", -1)
        val count = p.getLong("count", -1).coerceAtLeast(0)
        val delta = if (previous >= 0 && total >= previous) total - previous else 0
        p.edit().putLong("last", total).putLong("count", count + delta)
            .putBoolean("partial", p.getBoolean("partial", false) || (previous >= 0 && total < previous)).commit()
    }
    @Synchronized fun status(context: Context, value: String) {
        val p = prefs(context)
        val edit = p.edit().putString("status", value)
        if (value != "enabled") edit.putLong("last", -1).putBoolean("partial", true)
        edit.commit()
    }
    @Synchronized fun markPartial(context: Context) {
        prefs(context).edit().putBoolean("partial", true).commit()
    }
    @Synchronized fun snapshot(context: Context): Bundle {
        val p = prefs(context)
        return Bundle().apply {
            putString("stepWalkId", p.getString("walk", null))
            putString("stepToken", p.getString("token", null))
            if (p.getLong("count", -1) >= 0) putLong("steps", p.getLong("count", -1))
            putBoolean("stepsPartial", p.getBoolean("partial", false))
            putString("stepStatus", p.getString("status", "unknown"))
        }
    }
}
