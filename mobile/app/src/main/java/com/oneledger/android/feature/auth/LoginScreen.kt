package com.oneledger.android.feature.auth

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DarkMode
import androidx.compose.material.icons.outlined.LightMode
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import com.oneledger.android.core.designsystem.GlassCard
import com.oneledger.android.core.designsystem.OneLedgerThemeTokens
import dev.chrisbanes.haze.HazeState

@Composable
fun LoginScreen(
    uiState: LoginUiState,
    hazeState: HazeState,
    darkTheme: Boolean,
    onToggleDarkMode: () -> Unit,
    onServerUrlChange: (String) -> Unit,
    onTestServer: () -> Unit,
    onEmailChange: (String) -> Unit,
    onPasswordChange: (String) -> Unit,
    onTotpCodeChange: (String) -> Unit,
    onSubmitLogin: () -> Unit,
    onSubmitTotp: () -> Unit,
    onCancelTotp: () -> Unit,
) {
    val palette = OneLedgerThemeTokens.palette
    var passwordVisible by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .windowInsetsPadding(WindowInsets.statusBars)
            .imePadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "OneLedger",
                style = MaterialTheme.typography.titleLarge,
                color = palette.foreground,
            )
            Spacer(modifier = Modifier.width(8.dp))
            Surface(color = palette.accentSoft, shape = RoundedCornerShape(99.dp)) {
                Text(
                    text = "登录",
                    style = MaterialTheme.typography.labelMedium,
                    color = palette.accentInk,
                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp),
                )
            }
            Spacer(modifier = Modifier.weight(1f))
            IconButton(onClick = onToggleDarkMode) {
                Icon(
                    imageVector = if (darkTheme) Icons.Outlined.LightMode else Icons.Outlined.DarkMode,
                    contentDescription = if (darkTheme) "切换亮色" else "切换暗色",
                    tint = palette.foreground,
                )
            }
        }

        GlassCard(hazeState = hazeState, modifier = Modifier.fillMaxWidth()) {
            Column(
                modifier = Modifier.padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    text = "1. 自托管服务器地址",
                    style = MaterialTheme.typography.titleMedium,
                    color = palette.foreground,
                )
                OutlinedTextField(
                    value = uiState.serverUrl,
                    onValueChange = onServerUrlChange,
                    label = { Text("例如 http://10.0.2.2:8000 或 https://ledger.example.com") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                    modifier = Modifier.fillMaxWidth(),
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    val statusColor = if (uiState.serverCheckOk) palette.success else palette.danger
                    Text(
                        text = uiState.serverCheckMessage.orEmpty(),
                        style = MaterialTheme.typography.labelMedium,
                        color = if (uiState.serverCheckMessage != null) statusColor else palette.mutedForeground,
                        modifier = Modifier.weight(1f).padding(end = 8.dp),
                    )
                    OutlinedButton(
                        onClick = onTestServer,
                        enabled = !uiState.isTestingServer && uiState.serverUrl.isNotBlank(),
                        shape = RoundedCornerShape(99.dp),
                    ) {
                        if (uiState.isTestingServer) {
                            CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        } else {
                            Text("测试连接")
                        }
                    }
                }
            }
        }

        GlassCard(hazeState = hazeState, modifier = Modifier.fillMaxWidth()) {
            Column(
                modifier = Modifier.padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (uiState.pendingTotpToken == null) {
                    Text(
                        text = "2. 账号登录",
                        style = MaterialTheme.typography.titleMedium,
                        color = palette.foreground,
                    )
                    OutlinedTextField(
                        value = uiState.email,
                        onValueChange = onEmailChange,
                        label = { Text("管理员邮箱") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    OutlinedTextField(
                        value = uiState.password,
                        onValueChange = onPasswordChange,
                        label = { Text("密码") },
                        singleLine = true,
                        visualTransformation = if (passwordVisible) VisualTransformation.None else PasswordVisualTransformation(),
                        trailingIcon = {
                            IconButton(onClick = { passwordVisible = !passwordVisible }) {
                                Icon(
                                    imageVector = if (passwordVisible) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility,
                                    contentDescription = if (passwordVisible) "隐藏密码" else "显示密码",
                                )
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                    )
                } else {
                    Text(
                        text = "2. 两步验证 (TOTP)",
                        style = MaterialTheme.typography.titleMedium,
                        color = palette.foreground,
                    )
                    Text(
                        text = "请输入验证器 App 中当前的 6 位动态验证码",
                        style = MaterialTheme.typography.bodyMedium,
                        color = palette.mutedForeground,
                    )
                    OutlinedTextField(
                        value = uiState.totpCode,
                        onValueChange = onTotpCodeChange,
                        label = { Text("6 位验证码") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }

                if (!uiState.errorMessage.isNullOrBlank()) {
                    Text(
                        text = uiState.errorMessage,
                        style = MaterialTheme.typography.labelMedium,
                        color = palette.danger,
                    )
                }

                val isTotp = uiState.pendingTotpToken != null
                Button(
                    onClick = if (isTotp) onSubmitTotp else onSubmitLogin,
                    enabled = !uiState.isSubmitting && if (isTotp) {
                        uiState.totpCode.length == 6
                    } else {
                        uiState.serverUrl.isNotBlank() && uiState.email.isNotBlank() && uiState.password.isNotEmpty()
                    },
                    shape = RoundedCornerShape(99.dp),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = palette.primary,
                        contentColor = palette.primaryForeground,
                    ),
                    modifier = Modifier.fillMaxWidth().height(48.dp),
                ) {
                    if (uiState.isSubmitting) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp),
                            strokeWidth = 2.dp,
                            color = palette.primaryForeground,
                        )
                    } else {
                        Text(
                            text = if (isTotp) "验证并进入" else "登录",
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                }

                if (isTotp) {
                    Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                        TextButton(onClick = onCancelTotp) {
                            Text("返回修改账号", color = palette.mutedForeground)
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = "会话令牌使用 Tink AES256-GCM 结合 Android Keystore 加密存储，不依赖浏览器 Cookie。",
            style = MaterialTheme.typography.labelMedium,
            color = palette.mutedForeground,
        )
    }
}
