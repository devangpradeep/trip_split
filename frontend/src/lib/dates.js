export const todayISO = () => {
  const date = new Date();
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');

  return `${year}-${month}-${day}`;
};

export const isValidISODate = (value) => {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value || '');
  if (!match) return false;

  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const date = new Date(Date.UTC(year, month - 1, day));

  return (
    date.getUTCFullYear() === year &&
    date.getUTCMonth() === month - 1 &&
    date.getUTCDate() === day
  );
};

export const formatISODateForUI = (isoDate) => {
  if (!isValidISODate(isoDate)) return '';
  const [year, month, day] = isoDate.split('-');
  return `${day}/${month}/${year}`;
};

export const parseUIDateToISO = (displayDate) => {
  const normalized = (displayDate || '').trim();
  const match = /^(\d{1,2})\/(\d{1,2})\/(\d{4})$/.exec(normalized);
  if (!match) return null;

  const day = match[1].padStart(2, '0');
  const month = match[2].padStart(2, '0');
  const year = match[3];
  const isoDate = `${year}-${month}-${day}`;

  return isValidISODate(isoDate) ? isoDate : null;
};

export const isoDateToLocalDate = (isoDate) => {
  if (!isValidISODate(isoDate)) return new Date();

  const [year, month, day] = isoDate.split('-').map(Number);
  return new Date(year, month - 1, day);
};

export const localDateToISO = (date) => {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');

  return `${year}-${month}-${day}`;
};

export const formatExpenseDateLabel = (isoDate) => {
  if (!isValidISODate(isoDate)) return '';

  const expenseDate = isoDateToLocalDate(isoDate);
  const today = isoDateToLocalDate(todayISO());
  const dayDiff = Math.round((today - expenseDate) / 86400000);

  if (dayDiff === 0) return 'Today';
  if (dayDiff === 1) return 'Yesterday';
  if (dayDiff > 1 && dayDiff < 7) {
    return expenseDate.toLocaleDateString('en-US', { weekday: 'long' });
  }

  return expenseDate.toLocaleDateString('en-GB', {
    day: 'numeric',
    month: 'short',
    year: expenseDate.getFullYear() === today.getFullYear() ? undefined : 'numeric'
  });
};

export const buildCalendarDays = (viewDate) => {
  const firstOfMonth = new Date(viewDate.getFullYear(), viewDate.getMonth(), 1);
  const calendarStart = new Date(firstOfMonth);
  calendarStart.setDate(firstOfMonth.getDate() - firstOfMonth.getDay());

  return Array.from({ length: 42 }, (_item, index) => {
    const date = new Date(calendarStart);
    date.setDate(calendarStart.getDate() + index);
    return date;
  });
};

export const formatDateTimeForUI = (value) => {
  if (!value) return '--';

  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '--';

  return date.toLocaleString();
};
