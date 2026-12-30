// AGP 9 compiles Kotlin itself; only the Compose compiler plugin is added on top.
plugins {
    id("com.android.application") version "9.2.1" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.2.10" apply false
}
