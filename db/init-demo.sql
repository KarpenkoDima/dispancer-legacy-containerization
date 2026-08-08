-- Sanitized demo database for the public repository.
-- Contains no production or patient data from the inherited system.

SET NAMES utf8mb4;
SET time_zone = '+00:00';

CREATE TABLE IF NOT EXISTS `users` (
  `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT,
  `medCard` varchar(7) DEFAULT NULL,
  `codePacient` varchar(11) DEFAULT NULL,
  `lastName` varchar(21) DEFAULT NULL,
  `name` varchar(23) DEFAULT NULL,
  `middleName` varchar(16) DEFAULT NULL,
  `gender` varchar(6) DEFAULT NULL,
  `dateOfBirth` varchar(11) DEFAULT NULL,
  `age` varchar(9) DEFAULT NULL,
  `placeOfWork` varchar(41) DEFAULT NULL,
  `address1` varchar(33) DEFAULT NULL,
  `settlements` varchar(11) DEFAULT NULL,
  `streetName` varchar(29) DEFAULT NULL,
  `street` varchar(8) DEFAULT NULL,
  `streetNumber` varchar(12) DEFAULT NULL,
  `apartament` varchar(10) DEFAULT NULL,
  `firstTimeRegistered` varchar(19) DEFAULT NULL,
  `firstOffTheRegister` varchar(19) DEFAULT NULL,
  `secondTimeRegistered` varchar(20) DEFAULT NULL,
  `diagnosis` varchar(19) DEFAULT NULL,
  `education` varchar(23) DEFAULT NULL,
  `studies` varchar(7) DEFAULT NULL,
  `studiesWhere` varchar(22) DEFAULT NULL,
  `studiesNumber` varchar(13) DEFAULT NULL,
  `studiesClass` varchar(12) DEFAULT NULL,
  `worked` varchar(6) DEFAULT NULL,
  `whoLivesWith` varchar(16) DEFAULT NULL,
  `relationshipInformation` varchar(112) DEFAULT NULL,
  `dynamicsDZ` varchar(83) DEFAULT NULL,
  `registration` varchar(29) DEFAULT NULL,
  `removedFromTheRegister` varchar(31) DEFAULT NULL,
  `diagnosisDate` varchar(13) DEFAULT NULL,
  `disability` varchar(27) DEFAULT NULL,
  `disabilityFirs` varchar(14) DEFAULT NULL,
  `srokInval` varchar(10) DEFAULT NULL,
  `dinamics` varchar(69) DEFAULT NULL,
  `benefitCategory` varchar(15) DEFAULT NULL,
  `NotCapable` varchar(10) DEFAULT NULL,
  `recognizedAsIncompetent` varchar(23) DEFAULT NULL,
  `guardianDetails` varchar(71) DEFAULT NULL,
  `appns` varchar(5) DEFAULT NULL,
  `appnp` varchar(5) DEFAULT NULL,
  `ct` varchar(5) DEFAULT NULL,
  `plot` varchar(4) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `archive` (
  `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT,
  `medCard` varchar(7) DEFAULT NULL,
  `codePacient` varchar(11) DEFAULT NULL,
  `lastName` varchar(20) DEFAULT NULL,
  `name` varchar(18) DEFAULT NULL,
  `middleName` varchar(20) DEFAULT NULL,
  `gender` varchar(6) DEFAULT NULL,
  `dateOfBirth` varchar(11) DEFAULT NULL,
  `age` varchar(9) DEFAULT NULL,
  `placeOfWork` varchar(37) DEFAULT NULL,
  `address1` varchar(44) DEFAULT NULL,
  `settlements` varchar(11) DEFAULT NULL,
  `streetName` varchar(21) DEFAULT NULL,
  `street` varchar(9) DEFAULT NULL,
  `streetNumber` varchar(21) DEFAULT NULL,
  `apartament` varchar(10) DEFAULT NULL,
  `firstTimeRegistered` varchar(19) DEFAULT NULL,
  `firstOffTheRegister` varchar(19) DEFAULT NULL,
  `secondTimeRegistered` varchar(20) DEFAULT NULL,
  `diagnosis` varchar(17) DEFAULT NULL,
  `education` varchar(31) DEFAULT NULL,
  `studies` varchar(7) DEFAULT NULL,
  `studiesWhere` varchar(12) DEFAULT NULL,
  `studiesNumber` varchar(13) DEFAULT NULL,
  `studiesClass` varchar(12) DEFAULT NULL,
  `worked` varchar(6) DEFAULT NULL,
  `whoLivesWith` varchar(13) DEFAULT NULL,
  `relationshipInformation` varchar(168) DEFAULT NULL,
  `dynamicsDZ` varchar(13) DEFAULT NULL,
  `registration` varchar(19) DEFAULT NULL,
  `removedFromTheRegister` varchar(31) DEFAULT NULL,
  `diagnosisDate` varchar(13) DEFAULT NULL,
  `disability` varchar(22) DEFAULT NULL,
  `disabilityFirs` varchar(14) DEFAULT NULL,
  `srokInval` varchar(10) DEFAULT NULL,
  `dinamics` varchar(53) DEFAULT NULL,
  `benefitCategory` varchar(15) DEFAULT NULL,
  `NotCapable` varchar(10) DEFAULT NULL,
  `recognizedAsIncompetent` varchar(23) DEFAULT NULL,
  `guardianDetails` varchar(49) DEFAULT NULL,
  `appns` varchar(5) DEFAULT NULL,
  `appnp` varchar(5) DEFAULT NULL,
  `ct` varchar(5) DEFAULT NULL,
  `plot` varchar(4) DEFAULT NULL,
  `archive` varchar(7) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO `users`
  (`medCard`, `codePacient`, `lastName`, `name`, `middleName`, `gender`, `dateOfBirth`, `age`, `address1`, `settlements`, `streetName`, `street`, `streetNumber`, `apartament`, `registration`, `diagnosis`, `plot`)
VALUES
  ('D0001', 'DEMO-001', 'Демо', 'Пациент', 'Один', 'М', '01.01.1980', 'Взрослый', 'Demo City', 'Город', 'Тестовая', 'Улица', '1', '1', 'демо', 'F00.0', '1'),
  ('D0002', 'DEMO-002', 'Демо', 'Пациент', 'Два', 'Ж', '02.02.1990', 'Взрослый', 'Demo City', 'Город', 'Тестовая', 'Улица', '2', '2', 'демо', 'F00.0', '2');

INSERT INTO `archive`
  (`medCard`, `codePacient`, `lastName`, `name`, `middleName`, `gender`, `dateOfBirth`, `age`, `address1`, `settlements`, `streetName`, `street`, `streetNumber`, `apartament`, `registration`, `diagnosis`, `plot`, `archive`)
VALUES
  ('A0001', 'DEMO-A01', 'Архив', 'Демо', 'Пациент', 'М', '03.03.1970', 'Взрослый', 'Demo City', 'Город', 'Архивная', 'Улица', '3', '3', 'архив', 'F00.0', '3', 'yes');
