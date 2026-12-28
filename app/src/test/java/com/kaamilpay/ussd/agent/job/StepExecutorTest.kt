package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.JobStep
import com.kaamilpay.ussd.agent.api.StepOutcome
import com.kaamilpay.ussd.agent.api.StepTypes
import com.kaamilpay.ussd.agent.support.FakeUssdDriver
import com.kaamilpay.ussd.agent.ussd.ScreenRead
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import kotlin.time.Duration.Companion.seconds

/** One step at a time (Pu7-D-9): what each step type does on the dialog and what it reports. */
class StepExecutorTest {

    private val driver = FakeUssdDriver()
    private val executor = StepExecutor(driver) { 20.seconds }

    @Test
    fun `a read step at the start of a session has no screen to report`() = runTest {
        val session = UssdSession(driver)

        val report = executor.execute(JobStep(1, StepTypes.READ_RESULT, null, false), session)

        assertEquals(StepReport(1, StepOutcome.NO_SCREEN, null), report)
        assertEquals(emptyList<String>(), driver.calls)
    }

    @Test
    fun `after a timeout a read step does not report the screen before it`() = runTest {
        val withScreens = FakeUssdDriver(ScreenRead.Screen("first screen"))
        val stepExecutor = StepExecutor(withScreens) { 20.seconds }
        val session = UssdSession(withScreens)
        stepExecutor.execute(JobStep(1, StepTypes.DIAL, "*712#", false), session)
        stepExecutor.execute(JobStep(2, StepTypes.INPUT, "2", false), session)

        val report = stepExecutor.execute(JobStep(3, StepTypes.READ_RESULT, null, false), session)

        assertEquals(StepOutcome.NO_SCREEN, report!!.outcome)
        assertNull(report.screenText)
    }

    @Test
    fun `a very long screen is cut to 2000 characters`() = runTest {
        val long = "x".repeat(2500)
        val withLongScreen = FakeUssdDriver(ScreenRead.Screen(long))
        val stepExecutor = StepExecutor(withLongScreen) { 20.seconds }

        val report = stepExecutor.execute(JobStep(1, StepTypes.DIAL, "*712#", false), UssdSession(withLongScreen))

        assertEquals(2000, report!!.screenText!!.length)
    }

    @Test
    fun `a dial step without a code is a dial failure and nothing is dialled`() = runTest {
        val report = executor.execute(JobStep(1, StepTypes.DIAL, null, false), UssdSession(driver))

        assertEquals(StepOutcome.DIAL_FAILED, report!!.outcome)
        assertEquals(emptyList<String>(), driver.calls)
    }

    @Test
    fun `an unknown step type returns null and touches nothing`() = runTest {
        val report = executor.execute(JobStep(1, "SWIPE", "x", false), UssdSession(driver))

        assertNull(report)
        assertEquals(emptyList<String>(), driver.calls)
    }

    @Test
    fun `closing a session twice presses cancel once`() = runTest {
        val session = UssdSession(driver)

        session.close()
        session.close()

        assertEquals(listOf("cancel"), driver.calls)
    }
}
