"""Server-generated reports in Excel and PDF (APP-38)."""
from __future__ import annotations

import io
from dataclasses import dataclass

from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

from ..extensions import db
from ..models import Course, Exam, ExamScan, Group, Student
from ..utils import academic_year_bounds, current_academic_year, fmt_dt, now, today
from .school import FeeCalculator, held_counts, present_counts
from .rules import attendance_pct


@dataclass
class Report:
    title: str
    subtitle: str
    headers: list[str]
    rows: list[list]
    money_cols: tuple[int, ...] = ()


def _students(level_id=None, group_id=None):
    q = db.select(Student).where(Student.is_active.is_(True))
    if level_id:
        q = q.where(Student.level_id == level_id)
    if group_id:
        q = q.where(Student.group_id == group_id)
    return db.session.scalars(q.order_by(Student.full_name)).all()


def _filters_text(**filters) -> str:
    parts = [f"{k}: {v}" for k, v in filters.items() if v not in (None, "")]
    return " · ".join(parts) if parts else "all students"


def low_attendance(level_id=None, group_id=None, course_id=None, frm=None, to=None,
                   threshold: int = 75) -> Report:
    year_from, year_to = academic_year_bounds(current_academic_year())
    frm, to = frm or year_from, to or year_to
    students = [s for s in _students(level_id, group_id) if s.group_id]
    group_ids = {s.group_id for s in students}
    held = held_counts(frm, to, group_ids, course_id)
    present = present_counts(frm, to, [s.id for s in students], course_id)
    courses = {c.id: c for c in db.session.scalars(db.select(Course))}
    rows = []
    for s in students:
        for (gid, cid), n_held in sorted(held.items()):
            if gid != s.group_id:
                continue
            n_present = present.get((s.id, gid, cid), 0)
            pct = attendance_pct(n_present, n_held)
            if pct < threshold:
                rows.append([s.matricule, s.full_name, s.group.name, courses[cid].code,
                             n_present, n_held, f"{pct:.1f} %"])
    return Report(
        title=f"Low attendance (below {threshold} %)",
        subtitle=f"{frm.isoformat()} to {to.isoformat()} · "
        + _filters_text(level=level_id, group=group_id, course=course_id),
        headers=["Matricule", "Name", "Group", "Course", "Present", "Held", "Attendance"],
        rows=rows,
    )


def overdue_fees(level_id=None, group_id=None, on=None) -> Report:
    calc = FeeCalculator(on=on or today())
    rows = []
    for s in _students(level_id, group_id):
        fees = calc.fees(s)
        if fees["fee_status"] != "NOT_OK":
            continue
        rows.append([
            s.matricule, s.full_name, s.group.name if s.group else "",
            fees["total_amount"], fees["amount_paid"], fees["amount_due_now"],
            fees["amount_overdue"], fees["next_due_date"] or "",
        ])
    rows.sort(key=lambda r: -r[6])
    return Report(
        title="Overdue fees",
        subtitle=f"As of {calc.on.isoformat()} ({calc.year}) · "
        + _filters_text(level=level_id, group=group_id),
        headers=["Matricule", "Name", "Group", "Total", "Paid", "Due now", "Overdue", "Next due"],
        rows=rows,
        money_cols=(3, 4, 5, 6),
    )


def exam_list(exam_id=None, course_id=None, frm=None, to=None, level_id=None,
              group_id=None) -> Report:
    q = db.select(ExamScan, Exam).join(Exam, ExamScan.exam_id == Exam.id)
    if exam_id:
        q = q.where(Exam.id == exam_id)
    if course_id:
        q = q.where(Exam.course_id == course_id)
    if frm:
        q = q.where(Exam.exam_date >= frm)
    if to:
        q = q.where(Exam.exam_date <= to)
    if level_id or group_id:
        q = q.join(Student, ExamScan.student_id == Student.id)
        if level_id:
            q = q.where(Student.level_id == level_id)
        if group_id:
            q = q.where(Student.group_id == group_id)
    rows = []
    for scan, exam in db.session.execute(q.order_by(Exam.exam_date, Exam.id, ExamScan.scanned_at)):
        rows.append([
            exam.exam_date.isoformat(), exam.course.code, exam.hall, scan.student.matricule,
            scan.student.full_name, fmt_dt(scan.scanned_at).replace("T", " "),
            "Yes" if scan.is_eligible else "No", scan.reason or "",
            "Yes" if scan.override_applied else "",
        ])
    return Report(
        title="Exam attendance list",
        subtitle=_filters_text(exam=exam_id, course=course_id, level=level_id, group=group_id,
                               **{"from": frm, "to": to}),
        headers=["Date", "Course", "Hall", "Matricule", "Name", "Scanned at", "Eligible",
                 "Reason", "Override"],
        rows=rows,
    )


# ---- Rendering ---------------------------------------------------------------------------


def to_xlsx(report: Report) -> bytes:
    wb = Workbook()
    ws = wb.active
    ws.title = report.title[:31]
    ws.append([report.title])
    ws["A1"].font = Font(bold=True, size=14)
    ws.append([report.subtitle])
    ws.append([f"Generated {fmt_dt(now()).replace('T', ' ')}"])
    ws.append([])
    ws.append(report.headers)
    for cell in ws[5]:
        cell.font = Font(bold=True, color="FFFFFF")
        cell.fill = PatternFill("solid", fgColor="1F4E79")
    for row in report.rows:
        ws.append(row)
    for col in report.money_cols:
        for cells in ws.iter_rows(min_row=6, min_col=col + 1, max_col=col + 1):
            for cell in cells:
                cell.number_format = '#,##0 "FCFA"'
    for i, header in enumerate(report.headers):
        width = max([len(str(header))] + [len(str(r[i])) for r in report.rows[:500]])
        ws.column_dimensions[ws.cell(row=5, column=i + 1).column_letter].width = min(width + 3, 45)
    ws.freeze_panes = "A6"
    out = io.BytesIO()
    wb.save(out)
    return out.getvalue()


def _money(value) -> str:
    return f"{int(value):,}".replace(",", " ") + " FCFA"


def to_pdf(report: Report) -> bytes:
    out = io.BytesIO()
    doc = SimpleDocTemplate(out, pagesize=landscape(A4), leftMargin=12 * mm,
                            rightMargin=12 * mm, topMargin=12 * mm, bottomMargin=12 * mm,
                            title=report.title)
    styles = getSampleStyleSheet()
    cell = styles["BodyText"].clone("cell", fontSize=8, leading=10)
    story = [
        Paragraph(report.title, styles["Title"]),
        Paragraph(report.subtitle, styles["Normal"]),
        Paragraph(f"Generated {fmt_dt(now()).replace('T', ' ')} · {len(report.rows)} rows",
                  styles["Normal"]),
        Spacer(1, 6 * mm),
    ]
    data = [[Paragraph(f"<b>{h}</b>", cell) for h in report.headers]]
    for row in report.rows:
        data.append([
            Paragraph(_money(v) if i in report.money_cols else str(v), cell)
            for i, v in enumerate(row)
        ])
    if len(data) == 1:
        data.append([Paragraph("No rows match these filters.", cell)] + [""] * (len(report.headers) - 1))
    table = Table(data, repeatRows=1)
    table.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#DCE6F1")),
        ("GRID", (0, 0), (-1, -1), 0.25, colors.grey),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#F5F7FA")]),
    ]))
    story.append(table)
    doc.build(story)
    return out.getvalue()
