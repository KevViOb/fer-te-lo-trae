plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cr.fertelotrae.facturacion"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "cr.fertelotrae.facturacion"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val claveDeFirma = System.getenv("FER_FIRMA_ARCHIVO")
    val contrasenaDeFirma = System.getenv("FER_FIRMA_CONTRASENA")
    val conFirmaPropia = !claveDeFirma.isNullOrEmpty()

    signingConfigs {
        if (conFirmaPropia) {
            create("propia") {
                storeFile = file(claveDeFirma!!)
                storePassword = contrasenaDeFirma
                keyAlias = "fertelotrae"
                keyPassword = contrasenaDeFirma
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (conFirmaPropia) "propia" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
