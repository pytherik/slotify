<?php

ob_start();
session_start();

$timezone = date_default_timezone_set("Europe/Berlin");

$dbHost = '127.0.0.1';  // localhost, da Port 3306 nach außen gemappt ist
$dbPort = '3306';
$dbName = 'slotify';
$dbUser = 'root';
$dbPassword = 'root';  // Dein Docker-Passwort

// Create connection
$con = mysqli_connect($dbHost, $dbUser, $dbPassword, $dbName, $dbPort);

// Check connection
if (!$con) {
    die("Connection failed: " . mysqli_connect_error());
}

// Set charset to utf8mb4 for better character support
mysqli_set_charset($con, "utf8mb4");
if (mysqli_connect_errno()) {
	echo "Verbindung konnte nicht hergestellt werden: " . mysqli_connect_errno();
}
