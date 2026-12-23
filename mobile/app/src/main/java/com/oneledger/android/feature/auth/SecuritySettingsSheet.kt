package com.oneledger.android.feature.auth

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.oneledger.android.core.designsystem.OneLedgerThemeTokens
import com.oneledger.android.core.security.StoredSession

@Composable
fun SecuritySettingsSheetContent(
    session: StoredSession,
    serverUrl: String,
    biometricAvailable: Boolean,
    biometricLockEnabled: Boolean,
    onToggleBiometricLock: (Boolean) -> Unit,
    onLogout: () -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 24.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            text = "账号与安全",
            style = MaterialTheme.typography.titleMedium,
            color = palette.foreground,
        )
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                text = session.email,
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.SemiBold,
                color = palette.foreground,
            )
            Text(
                text = "主币种：${session.baseCurrency}  ·  时区：${session.timezone}",
                style = MaterialTheme.typography.labelMedium,
                color = palette.mutedForeground,
            )
            Text(
                text = "服务器：${serverUrl.ifBlank { "未配置" }}",
                style = MaterialTheme.typography.labelMedium,
                color = palette.mutedForeground,
            )
        }

        HorizontalDivider(color = palette.borderStrong)

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Column(modifier = Modifier.weight(1f).padding(end = 12.dp)) {
                Text(
                    text = "指纹 / 面容应用锁",
                    style = MaterialTheme.typography.bodyMedium,
                    color = palette.foreground,
                )
                Text(
                    text = if (biometricAvailable) {
                        "切回前台时要求生物识别或设备锁屏解锁"
                    } else {
                        "当前设备未配置指纹 / 面容验证"
                    },
                    style = MaterialTheme.typography.labelMedium,
                    color = palette.mutedForeground,
                )
            }
            Switch(
                checked = biometricLockEnabled,
                enabled = biometricAvailable || biometricLockEnabled,
                onCheckedChange = onToggleBiometricLock,
            )
        }

        Spacer(modifier = Modifier.height(4.dp))
        OutlinedButton(
            onClick = onLogout,
            shape = RoundedCornerShape(99.dp),
            colors = ButtonDefaults.outlinedButtonColors(contentColor = palette.danger),
            modifier = Modifier.fillMaxWidth().height(44.dp),
        ) {
            Text("退出登录", fontWeight = FontWeight.SemiBold)
        }
        Spacer(modifier = Modifier.height(18.dp))
    }
}
