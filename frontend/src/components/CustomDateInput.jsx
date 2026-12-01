import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { CalendarDays, ChevronLeft, ChevronRight } from 'lucide-react';
import {
  buildCalendarDays,
  formatISODateForUI,
  isValidISODate,
  isoDateToLocalDate,
  localDateToISO,
  parseUIDateToISO,
  todayISO
} from '../lib/dates';

const monthLabelFormatter = new Intl.DateTimeFormat('en-US', { month: 'long', year: 'numeric' });
const weekdayLabels = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

const CustomDateInput = ({ value, onChange, required = false, disabled = false, id, scrollCalendarIntoView = false }) => {
  const [displayValue, setDisplayValue] = useState(formatISODateForUI(value));
  const [open, setOpen] = useState(false);
  const [viewDate, setViewDate] = useState(isoDateToLocalDate(value));
  const rootRef = useRef(null);
  const calendarRef = useRef(null);
  const selectedISODate = isValidISODate(value) ? value : '';
  const viewMonth = viewDate.getMonth();

  useLayoutEffect(() => {
    if (!open || !scrollCalendarIntoView) return;

    const container = rootRef.current.closest('.create-expense-scroll');
    if (!container) return;

    const calendarBounds = calendarRef.current.getBoundingClientRect();
    const containerBounds = container.getBoundingClientRect();
    // Scroll only the fields so the dialog heading and actions stay in place.
    if (calendarBounds.bottom > containerBounds.bottom) {
      container.scrollTop += calendarBounds.bottom - containerBounds.bottom;
    } else if (calendarBounds.top < containerBounds.top) {
      container.scrollTop += calendarBounds.top - containerBounds.top;
    }
  }, [open, scrollCalendarIntoView]);

  useEffect(() => {
    setDisplayValue(formatISODateForUI(value));
    setViewDate(isoDateToLocalDate(value));
  }, [value]);

  useEffect(() => {
    const handleDocumentClick = (event) => {
      if (!rootRef.current?.contains(event.target)) {
        setOpen(false);
      }
    };

    document.addEventListener('mousedown', handleDocumentClick);
    document.addEventListener('touchstart', handleDocumentClick);

    return () => {
      document.removeEventListener('mousedown', handleDocumentClick);
      document.removeEventListener('touchstart', handleDocumentClick);
    };
  }, []);

  useEffect(() => {
    const handleEscape = (event) => {
      if (open && event.key === 'Escape') {
        event.preventDefault();
        setOpen(false);
      }
    };

    document.addEventListener('keydown', handleEscape);
    return () => document.removeEventListener('keydown', handleEscape);
  }, [open]);

  const commitValue = () => {
    const parsedDate = parseUIDateToISO(displayValue);
    if (parsedDate) {
      onChange(parsedDate);
      setDisplayValue(formatISODateForUI(parsedDate));
      setViewDate(isoDateToLocalDate(parsedDate));
      return;
    }

    setDisplayValue(formatISODateForUI(value));
  };

  const openDatePicker = () => {
    if (disabled) return;
    setOpen((prev) => !prev);
  };

  const changeMonth = (offset) => {
    setViewDate((prev) => new Date(prev.getFullYear(), prev.getMonth() + offset, 1));
  };

  const selectDate = (date) => {
    const nextDate = localDateToISO(date);
    onChange(nextDate);
    setDisplayValue(formatISODateForUI(nextDate));
    setViewDate(date);
    setOpen(false);
  };

  return (
    <div ref={rootRef} className="custom-date-input">
      <input
        id={id}
        type="text"
        className="custom-date-text-input"
        inputMode="numeric"
        placeholder="DD/MM/YYYY"
        value={displayValue}
        onChange={(e) => setDisplayValue(e.target.value)}
        onBlur={commitValue}
        onKeyDown={(e) => {
          if (e.key === 'Enter') {
            e.preventDefault();
            commitValue();
            setOpen(false);
          }
        }}
        required={required}
        disabled={disabled}
        maxLength={10}
        autoComplete="off"
      />
      <button
        type="button"
        className="custom-date-picker-btn"
        onClick={openDatePicker}
        disabled={disabled}
        aria-label="Open calendar"
      >
        <CalendarDays size={16} />
      </button>
      {open && (
        <div ref={calendarRef} className="custom-date-calendar" role="dialog" aria-label="Choose date">
          <div className="custom-date-calendar-header">
            <button type="button" className="custom-date-nav-btn" onClick={() => changeMonth(-1)} aria-label="Previous month">
              <ChevronLeft size={17} />
            </button>
            <div className="custom-date-month-label">{monthLabelFormatter.format(viewDate)}</div>
            <button type="button" className="custom-date-nav-btn" onClick={() => changeMonth(1)} aria-label="Next month">
              <ChevronRight size={17} />
            </button>
          </div>
          <div className="custom-date-weekdays" aria-hidden="true">
            {weekdayLabels.map((label, index) => (
              <span key={`${label}-${index}`}>{label}</span>
            ))}
          </div>
          <div className="custom-date-grid">
            {buildCalendarDays(viewDate).map((date) => {
              const isoDate = localDateToISO(date);
              const isSelected = isoDate === selectedISODate;
              const isToday = isoDate === todayISO();
              const isOutsideMonth = date.getMonth() !== viewMonth;

              return (
                <button
                  key={isoDate}
                  type="button"
                  className={`custom-date-day ${isSelected ? 'selected' : ''} ${isToday ? 'today' : ''} ${isOutsideMonth ? 'muted' : ''}`}
                  onClick={() => selectDate(date)}
                  aria-pressed={isSelected}
                >
                  {date.getDate()}
                </button>
              );
            })}
          </div>
          <div className="custom-date-calendar-footer">
            <button type="button" className="custom-date-footer-btn" onClick={() => selectDate(new Date())}>
              Today
            </button>
          </div>
        </div>
      )}
    </div>
  );
};

export default CustomDateInput;
