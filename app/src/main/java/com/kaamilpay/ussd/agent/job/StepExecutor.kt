package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.JobStep
import com.kaamilpay.ussd.agent.api.StepOutcome
import com.kaamilpay.ussd.agent.api.StepTypes
import com.kaamilpay.ussd.agent.config.ContractLimits
import com.kaamilpay.ussd.agent.ussd.InputResult
import com.kaamilpay.ussd.agent.ussd.ScreenRead
import com.kaamilpay.ussd.agent.ussd.UssdDriver
import kotlin.time.Duration

/**
 * Executes one job step on the USSD dialog and says what happened, raw (Pu7-D-9): `DIAL` dials and reads,
 * `INPUT` / `INPUT_PIN` send and read, `READ_RESULT` / `READ_AND_CANCEL` send nothing and report the last screen of
 * this session. Returns null for a step type this app does not know.
 */
class StepExecutor(
    private val driver: UssdDriver,
    private val stepTimeout: () -> Duration,
) {
    suspend fun execute(step: JobStep, session: UssdSession): StepReport? = when (step.stepType) {
        StepTypes.DIAL -> dial(step, session)
        StepTypes.INPUT, StepTypes.INPUT_PIN -> input(step, session)
        StepTypes.READ_RESULT, StepTypes.READ_AND_CANCEL -> lastScreen(step, session)
        else -> null
    }

    private suspend fun dial(step: JobStep, session: UssdSession): StepReport {
        val code = step.inputValue
        if (code.isNullOrEmpty() || !driver.dial(code)) {
            return StepReport(step.stepNumber, StepOutcome.DIAL_FAILED, null)
        }
        return read(step, session)
    }

    private suspend fun input(step: JobStep, session: UssdSession): StepReport {
        val value = step.inputValue
        if (value == null) {
            return StepReport(step.stepNumber, StepOutcome.INPUT_REJECTED, null)
        }
        return when (driver.sendInput(value)) {
            InputResult.SENT -> read(step, session)
            InputResult.REJECTED -> StepReport(step.stepNumber, StepOutcome.INPUT_REJECTED, null)
            InputResult.NO_DIALOG -> StepReport(step.stepNumber, StepOutcome.SESSION_CLOSED, null)
        }
    }

    private suspend fun read(step: JobStep, session: UssdSession): StepReport {
        return when (val screen = driver.readScreen(stepTimeout())) {
            is ScreenRead.Screen -> screenReport(step, session, screen.text)
            ScreenRead.NoScreen -> noScreen(step, session, StepOutcome.NO_SCREEN)
            ScreenRead.DialogClosed -> noScreen(step, session, StepOutcome.SESSION_CLOSED)
        }
    }

    private fun screenReport(step: JobStep, session: UssdSession, text: String): StepReport {
        val cut = text.take(ContractLimits.SCREEN_TEXT_MAX_CHARS)
        session.rememberScreen(cut)
        return StepReport(step.stepNumber, StepOutcome.SCREEN, cut)
    }

    private fun noScreen(step: JobStep, session: UssdSession, outcome: StepOutcome): StepReport {
        session.forgetScreen()
        return StepReport(step.stepNumber, outcome, null)
    }

    private fun lastScreen(step: JobStep, session: UssdSession): StepReport {
        val text = session.lastScreen ?: return StepReport(step.stepNumber, StepOutcome.NO_SCREEN, null)
        return StepReport(step.stepNumber, StepOutcome.SCREEN, text)
    }
}
