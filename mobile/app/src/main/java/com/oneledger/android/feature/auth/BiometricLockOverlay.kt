package com.oneledger.android.feature.auth

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Fingerprint
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.oneledger.android.core.designsystem.GlassCard
import com.oneledger.android.core.designsystem.OneLedgerThemeTokens
import dev.chrisbanes.haze.HazeState

@Composable
fun BiometricLockOverlay(
    hazeState: HazeState,
    errorMessage: String?,
    onUnlockClick: () -> Unit,
    onLogoutClick: () -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
        contentAlignment = Alignment.Center,
    ) {
        GlassCard(
            hazeState = hazeState,
            modifier = Modifier.fillMaxWidth(),
            blurRadius = 24.dp,
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp, vertical = 28.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Icon(
                    imageVector = Icons.Outlined.Fingerprint,
                    contentDescription = "生物识别锁",
                    tint = palette.accentInk,
                    modifier = Modifier.size(48.dp),
                )
                Text(
                    text = "OneLedger 已锁定",
                    style = MaterialTheme.typography.titleLarge,
                    color = palette.foreground,
                )
                Text(
                    text = "验证指纹或面容后查看资产与账本数据",
                    style = MaterialTheme.typography.bodyMedium,
                    color = palette.mutedForeground,
                    textAlign = TextAlign.Center,
                )
                if (!errorMessage.isNullOrBlank()) {
                    Text(
                        text = errorMessage,
                        style = MaterialTheme.typography.labelMedium,
                        color = palette.danger,
                        textAlign = TextAlign.Center,
                    )
                }
                Spacer(modifier = Modifier.height(4.dp))
                Button(
                    onClick = onUnlockClick,
                    shape = RoundedCornerShape(99.dp),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = palette.primary,
                        contentColor = palette.primaryForeground,
                    ),
                    modifier = Modifier.fillMaxWidth().height(46.dp),
                ) {
                    Text("验证指纹 / 面容解锁", fontWeight = FontWeight.SemiBold)
                }
                TextButton(onClick = onLogoutClick) {
                    Text("退出登录", color = palette.mutedForeground)
                }
            }
        }
    }
}
