package com.kaamilpay.ussd.agent

import android.app.Application

/** Builds the [AgentGraph] once per process; services, receivers and screens take their parts from it. */
class AgentApplication : Application() {

    lateinit var graph: AgentGraph
        private set

    override fun onCreate() {
        super.onCreate()
        graph = AgentGraph(this)
    }
}
