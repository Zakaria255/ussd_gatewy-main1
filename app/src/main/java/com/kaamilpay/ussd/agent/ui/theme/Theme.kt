package com.kaamilpay.ussd.agent.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable

/** Material 3 with the KaamilPay palette: green primary, navy secondary, red error (Pu7-D-16). Light only. */
private val AgentColorScheme = lightColorScheme(
    primary = AgentColors.Green,
    onPrimary = AgentColors.White,
    primaryContainer = AgentColors.GreenSoft,
    onPrimaryContainer = AgentColors.GreenDark,
    secondary = AgentColors.Navy,
    onSecondary = AgentColors.White,
    secondaryContainer = AgentColors.NavySoft,
    onSecondaryContainer = AgentColors.Navy,
    tertiary = AgentColors.Success,
    onTertiary = AgentColors.White,
    tertiaryContainer = AgentColors.SuccessSoft,
    onTertiaryContainer = AgentColors.Success,
    error = AgentColors.Danger,
    onError = AgentColors.White,
    errorContainer = AgentColors.DangerSoft,
    onErrorContainer = AgentColors.Danger,
    background = AgentColors.Surface2,
    onBackground = AgentColors.Ink,
    surface = AgentColors.Surface,
    onSurface = AgentColors.Ink,
    surfaceVariant = AgentColors.Surface2,
    onSurfaceVariant = AgentColors.Ink2,
    outline = AgentColors.Ink3,
    outlineVariant = AgentColors.Line,
)

@Composable
fun AgentTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = AgentColorScheme, typography = AgentTypography, content = content)
}
