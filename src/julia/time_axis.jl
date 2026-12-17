# Helpers to convert calendar dates into positions on an hourly time axis.
#
# All hourly series in this project start on 1 January of some year at 00:00 and contain
# 24 values per day (no daylight-saving gaps or duplicates). Hour 1 is 00:00-01:00 on
# 1 January of the first year of the series.

"""
    is_leap_year(year)

Gregorian leap year test.
"""
is_leap_year(year) = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0

"""
    days_in_month(year, month)
"""
function days_in_month(year, month)
    month == 2 && return is_leap_year(year) ? 29 : 28
    return month in (4, 6, 9, 11) ? 30 : 31
end

"""
    day_number(series_start_year, year, month, day)

1-based day index of `day/month/year` on a daily axis that starts on 1 January of
`series_start_year`.
"""
function day_number(series_start_year, year, month, day)
    n = 0
    for y in series_start_year:year-1
        n += is_leap_year(y) ? 366 : 365
    end
    for m in 1:month-1
        n += days_in_month(year, m)
    end
    return n + day
end

"""
    first_hour(series_start_year, year, month, day)

1-based index of the first hour (00:00-01:00) of the given day on an hourly axis that starts
on 1 January of `series_start_year`.
"""
first_hour(series_start_year, year, month, day) = (day_number(series_start_year, year, month, day) - 1) * 24 + 1

"""
    last_hour(series_start_year, year, month, day)

1-based index of the last hour (23:00-24:00) of the given day.
"""
last_hour(series_start_year, year, month, day) = day_number(series_start_year, year, month, day) * 24

"""
    year_range(series_start_year, first_year, last_year)

Hour indices covering 1 Jan `first_year` to 31 Dec `last_year`, on an axis starting in
`series_start_year`.
"""
year_range(series_start_year, first_year, last_year) =
    first_hour(series_start_year, first_year, 1, 1):last_hour(series_start_year, last_year, 12, 31)

"""
    year_of_hours(first_year, last_year)

Vector with, for every hour of the period, the calendar year it belongs to.
"""
year_of_hours(first_year, last_year) =
    reduce(vcat, [fill(y, (365 + is_leap_year(y)) * 24) for y in first_year:last_year])
