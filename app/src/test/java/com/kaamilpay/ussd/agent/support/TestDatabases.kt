package com.kaamilpay.ussd.agent.support

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.kaamilpay.ussd.agent.data.AgentDatabase

/** Room databases for Robolectric tests: in memory, or a file that survives a close (a process restart). */
object TestDatabases {

    fun inMemory(): AgentDatabase = Room
        .inMemoryDatabaseBuilder(context(), AgentDatabase::class.java)
        .allowMainThreadQueries()
        .build()

    fun file(name: String): AgentDatabase = Room
        .databaseBuilder(context(), AgentDatabase::class.java, name)
        .allowMainThreadQueries()
        .build()

    private fun context(): Context = ApplicationProvider.getApplicationContext()
}
