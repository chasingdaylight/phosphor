//! The constants of astronomy and the units, in one place. The orbits are in
//! the files beside this one.
//!
//! Each constant names its source; one without is a definition or a round
//! number. "Meeus" is Jean Meeus, "Astronomical Algorithms", 2nd edition
//! (1998).
const std = @import("std");

// Lengths, in meters.

/// As in the Digistar model files; 0.002 % short.
pub const light_year = 9.460528404879359e15;
/// The international mile, by definition (1959).
pub const mile = 1609.344;
/// By definition: IAU 2012, resolution B2.
pub const astronomical_unit = 149597870700.0;
/// The distance at which the astronomical unit spans one arc second
/// (IAU 2015, resolution B2).
pub const parsec = astronomical_unit / arc_second;
/// The parallax of a star one light year away, in arc seconds.
pub const light_year_parallax = astronomical_unit / light_year / arc_second;

// Time, in days.

/// The Julian date of the epoch J2000: 2000-01-01, noon.
pub const jdj2k = 2451545.0;
/// The Julian date at which the modified Julian date is 0. This is the
/// USNO convention, which SOFA and the IERS use.
pub const mjd_epoch_usno = 2400000.5;
/// The year of the places of our own stars, and of most catalogs.
pub const star_epoch = 2000.0;
/// The years of the star places in the catalogs of Hipparcos and Gaia (its
/// third data release), by their own documentation.
pub const hipparcos_epoch = 1991.25;
pub const gaia_epoch = 2016.0;
/// The Julian date of the start of 1970, from which computers count.
pub const unix_epoch = 2440587.5;
/// The Julian date on which the Gregorian calendar begins, 1582-10-15; the
/// day before is October 4 of the Julian calendar.
pub const gregorian_calendar = 2299160.5;
pub const seconds_per_day = 86400.0;
pub const days_per_julian_year = 365.25;
pub const days_per_century = 100 * days_per_julian_year;
/// The mean calendar year, by which `date` counts.
pub const days_per_gregorian_year = 365.2425;
pub const days_per_gregorian_century = 100 * days_per_gregorian_year;
/// The calendar repeats after so many years, weekdays included.
pub const years_per_gregorian_cycle = 400;
pub const days_per_gregorian_cycle = 146097;
/// The year of the orbits in the planet editor: the tropical year, rounded.
pub const days_per_tropical_year = 365.2422;
/// From January, in a year without a leap day.
pub const days_in_month = [12]u8{ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };

// Calendar conversion.

/// For converting a calendar date to a Julian date and back, as in
/// `../show/calendar.zig`. The method and its numbers are from Meeus, chapter
/// 7; the numbers are not lengths of real months or years. It counts whole
/// days in years that begin on March 1, so that a leap day is the last day of
/// its year and does not move the months after it. January and February are
/// months 13 and 14 of the year before.
pub const calendar_count = struct {
    /// Added to a year to get the years counted. The count begins with March of
    /// the year -4716 (4717 BC): the last year divisible by 4 whose March is
    /// before the Julian date 0, which is January 1 of -4712. So the count of
    /// days is positive for every Julian date from 0, and every fourth year from
    /// the beginning is a leap year.
    pub const years_before_zero = 4716;
    /// Subtracted from the days counted to get the day number, which is the
    /// Julian date at noon: March 1 of -4716 is day 1 of the count and has the
    /// number -1401.
    pub const days_before_julian_date = 1402;
    /// The mean length of the months from March on, which repeat 31, 30, 31, 30,
    /// 31 days: 153 days in 5 months are 30.6. Times the month number plus 1,
    /// rounded down, it gives the days before that month. The 0.0001 is for the
    /// way back, from days to the month: March 31, August 31, and January 31 are
    /// a whole number of times 30.6, and would be taken for the next month.
    pub const days_per_month = 30.6001;
    /// That product for March, month 3: 4 * 30.6, rounded down. It is in every
    /// sum of days, and so is subtracted again.
    pub const days_at_march = 122;
    /// The day number from which the Gregorian centuries are counted, to know how
    /// many leap days were left out: March 1 of the year 400 by that calendar,
    /// day 1867217, less 0.75. With the 0.75, dividing by the mean century
    /// (`days_per_gregorian_century`) reaches the next whole number exactly on
    /// March 1 of each year that ends in 00.
    pub const gregorian_centuries_from = 1867216.25;
};

/// Of the solar system clock, `../sky/clock.zig`.
pub const ticks_per_second = 600;

// Speed.

/// Light years in 1000 years for one kilometer per second.
pub const light_years_per_km_s = 1000 * seconds_per_day * days_per_julian_year * 1000 / light_year;

// Angles.

/// In radians.
pub const arc_second = std.math.pi / 648000.0;
/// The tilt of the Earth's axis to its orbit at J2000 (23 deg 26' 21.406";
/// IAU 2006), in radians. For other dates see `../sky/precession.zig`.
pub const obliquity = precession.tilt[0] * arc_second;
/// How the Earth's axis turns: the model P03 (N. Capitaine, P. T. Wallace,
/// and J. Chapront, 2003), adopted by the IAU in 2006, without its terms
/// beyond the cube. Each list is arc seconds: factors of 1, the centuries
/// from J2000, their square, and their cube.
pub const precession = struct {
    /// Tilt of the equator to the ecliptic of the date.
    pub const tilt = [4]f64{ 84381.406, -46.836769, -0.0001831, 0.0020034 };
    /// The three turns from the equator and equinox of J2000 to those of the
    /// date: about the old pole, about the new one, and between the two poles.
    pub const zeta = [4]f64{ 2.650545, 2306.083227, 0.2988499, 0.01801828 };
    pub const z = [4]f64{ -2.650545, 2306.077181, 1.0927348, 0.01826837 };
    pub const theta = [4]f64{ 0, 2004.191903, -0.4294934, -0.04182264 };
    /// Years in which the poles go once around those of the ecliptic, at the
    /// 5028.796 arc seconds per century of the model.
    pub const period = 25772.0;
};
/// The north pole of the galaxy and the direction of its longitude 0, in
/// degrees on the equator of J2000: the IAU galactic system of 1958, turned
/// to J2000 as in the Hipparcos Catalogue (ESA SP-1200, volume 1, section
/// 1.5.3).
pub const galaxy = struct {
    pub const pole_ra = 192.85948;
    pub const pole_dec = 27.12825;
    pub const center_ra = 266.40499;
    pub const center_dec = -28.93617;
};

/// Of right ascension.
pub const degrees_per_hour = 15.0;

/// Greenwich mean sidereal time at J2000 and its growth per day, in degrees:
/// the IAU 1982 expression as in Meeus, equation 12.4.
pub const sidereal_at_j2000 = 280.46061837;
pub const sidereal_per_day = 360.98564736629;

// Masses.

/// The mass of the Earth in Moon masses: from the IAU 2009 system of
/// constants, rounded.
pub const earth_per_moon = 81.30057;
/// The mass of the Earth and the Moon times the gravitational constant, in
/// m^3/s^2; that of the Earth is from the IAU 2009 system of constants.
pub const earth_moon_gravity = 3.986004418e14 * (1.0 + 1.0 / earth_per_moon);
