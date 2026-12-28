package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.api.Job
import com.kaamilpay.ussd.agent.api.JobStep
import com.kaamilpay.ussd.agent.api.StepTypes

/** Jobs as the gateway hands them out: the seeded EVC Plus flows of phase u2 with their placeholders resolved. */
object TestJobs {

    const val PIN = "4791"

    /** EVC Plus pay-out, nine steps (V3252 `EVC_SEND_MONEY`); the PIN is typed twice. */
    fun evcPayout(transactionId: Long = 501, nextStepNumber: Int? = 1) = Job(
        transactionId = transactionId,
        transactionReference = "UGT-$transactionId",
        type = "PAYOUT",
        attemptNumber = 1,
        providerCode = "EVC_PLUS",
        steps = listOf(
            JobStep(1, StepTypes.DIAL, "*712#", false),
            JobStep(2, StepTypes.INPUT_PIN, PIN, true),
            JobStep(3, StepTypes.INPUT, "2", false),
            JobStep(4, StepTypes.INPUT, "618359265", false),
            JobStep(5, StepTypes.INPUT, "1", false),
            JobStep(6, StepTypes.INPUT, "10", false),
            JobStep(7, StepTypes.INPUT_PIN, PIN, true),
            JobStep(8, StepTypes.INPUT, "1", false),
            JobStep(9, StepTypes.READ_RESULT, null, false),
        ),
        nextStepNumber = nextStepNumber,
    )

    /** Sahal name check, two steps (V3252 `SAHAL_NAME_CHECK`). */
    fun sahalNameCheck(transactionId: Long = 601) = Job(
        transactionId = transactionId,
        transactionReference = "UGT-$transactionId",
        type = "NAME_CHECK",
        attemptNumber = 1,
        providerCode = "SAHAL",
        steps = listOf(
            JobStep(1, StepTypes.DIAL, "*883*907000111*1#", false),
            JobStep(2, StepTypes.READ_AND_CANCEL, null, false),
        ),
        nextStepNumber = 1,
    )

    /** The screens of the u3 walkthrough scenario `evc_payout_success.json`, steps 1-8. */
    val evcPayoutScreens = listOf(
        "Fadlan Geli PIN-kaaga",
        "1. Itus Haraaga\n2. Uwareeji EVCPlus\n3. Ku shubo Airtime",
        "Fadlan Geli Mobile-ka",
        "Khidmada ma xisaabtada ayaa laga jarayaa? 1.Haa 2.Maya",
        "Fadlan Geli lacagta",
        "Fadlan Geli AdminPIN-kaaga",
        "Ma hubtaa inaad \$10 u wareejisid MUHANAD CALI SHARIIF(618359265)? 1.Haa 2.Maya",
        "[-EVCPlus-] \$10 Ayaad uwareejisay MUHANAD CALI SHARIIF(618359265), Tel: +252618359265",
    )
}
