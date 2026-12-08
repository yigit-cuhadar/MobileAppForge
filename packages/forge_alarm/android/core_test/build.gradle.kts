plugins {
    kotlin("jvm") version "2.4.20"
}

repositories {
    mavenCentral()
}

kotlin {
    sourceSets {
        main {
            kotlin.srcDir("../src/main/kotlin/dev/mobileappforge/forge_alarm/core")
        }
    }
}

dependencies {
    testImplementation(kotlin("test-junit"))
}
