package com.astr.app

import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.StatFs
import android.view.Surface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.cos
import kotlin.math.sin

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "astr/sky_orientation")
            .setStreamHandler(SkyOrientation())
        // Free bytes on the volume that holds the catalogue releases (D-08). The Dart
        // side passes the app-support path, so the answer is for that volume.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "astr/catalogue_storage")
            .setMethodCallHandler { call, result ->
                if (call.method != "freeBytes") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("bad_arguments", "A path is required.", null)
                    return@setMethodCallHandler
                }
                try {
                    result.success(StatFs(path).availableBytes)
                } catch (e: IllegalArgumentException) {
                    result.error("unreadable", "The volume could not be read.", null)
                }
            }
    }

    private inner class SkyOrientation : EventChannel.StreamHandler, SensorEventListener {
        private val sensors = getSystemService(SENSOR_SERVICE) as SensorManager
        private val matrix = FloatArray(9)
        private val rotated = FloatArray(9)
        private var stream: EventChannel.EventSink? = null
        private var declination = 0.0
        private val gyro = FloatArray(3)
        private var gyroTimestamp = 0L
        private var accuracy = SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM

        override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
            val position = arguments as? List<*>
            val latitude = (position?.getOrNull(0) as? Number)?.toFloat() ?: 0f
            val longitude = (position?.getOrNull(1) as? Number)?.toFloat() ?: 0f
            declination = Math.toRadians(
                GeomagneticField(latitude, longitude, 0f, System.currentTimeMillis())
                    .declination.toDouble()
            )
            val sensor = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
            if (sensor == null || !sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)) {
                events.error("unavailable", "A north-referenced orientation sensor is unavailable.", null)
                return
            }
            accuracy = SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM
            gyroTimestamp = 0L
            sensors.getDefaultSensor(Sensor.TYPE_GYROSCOPE)?.let {
                sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME)
            }
            stream = events
        }

        override fun onCancel(arguments: Any?) {
            sensors.unregisterListener(this)
            stream = null
        }

        override fun onAccuracyChanged(sensor: Sensor, value: Int) {
            if (sensor.type == Sensor.TYPE_ROTATION_VECTOR) accuracy = value
        }

        override fun onSensorChanged(event: SensorEvent) {
            if (event.sensor.type == Sensor.TYPE_GYROSCOPE) {
                event.values.copyInto(gyro, endIndex = gyro.size)
                gyroTimestamp = event.timestamp
                return
            }
            SensorManager.getRotationMatrixFromVector(matrix, event.values)
            val screen = window.decorView.display?.rotation ?: Surface.ROTATION_0
            val axes = when (screen) {
                Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
                Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
                Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
                else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
            }
            SensorManager.remapCoordinateSystem(matrix, axes.first, axes.second, rotated)
            val c = cos(declination)
            val s = sin(declination)
            fun east(axis: Int) = rotated[axis] * c + rotated[axis + 3] * s
            fun north(axis: Int) = -rotated[axis] * s + rotated[axis + 3] * c
            val freshGyro = gyroTimestamp != 0L &&
                kotlin.math.abs(event.timestamp - gyroTimestamp) <= 100_000_000L
            val (gx, gy) = when (screen) {
                Surface.ROTATION_90 -> -gyro[1] to gyro[0]
                Surface.ROTATION_180 -> -gyro[0] to -gyro[1]
                Surface.ROTATION_270 -> gyro[1] to -gyro[0]
                else -> gyro[0] to gyro[1]
            }
            stream?.success(listOf(
                -east(2), -north(2), -rotated[8].toDouble(),
                east(1), north(1), rotated[7].toDouble(),
                accuracy >= SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM,
                gx.toDouble().takeIf { freshGyro },
                gy.toDouble().takeIf { freshGyro },
                gyro[2].toDouble().takeIf { freshGyro },
                event.timestamp / 1_000_000_000.0,
                screen
            ))
        }
    }
}
