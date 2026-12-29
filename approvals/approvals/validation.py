# Copyright (c) 2026, AgriTheory and contributors
# For license information, please see license.txt

import frappe
from frappe import _
from frappe.model.document import Document

from approvals.approvals.user_approvals import in_install_or_patch, uda_filters


def doctype_has_approval_rules(doctype: str, approver_type: str | None = None) -> bool:
	filters = {"approval_doctype": doctype, "enabled": 1}
	if approver_type:
		filters["approver_type"] = approver_type
	return bool(frappe.db.exists("Document Approval Rule", filters))


def get_role_rule(doctype: str, role: str):
	return frappe.get_cached_doc(
		"Document Approval Rule",
		{"approval_doctype": doctype, "approval_role": role, "approver_type": "Role"},
	)


def get_role_rule_roles(doctype: str) -> list[str]:
	return [
		role
		for role in frappe.get_all(
			"Document Approval Rule",
			filters={"approval_doctype": doctype, "approver_type": "Role"},
			pluck="approval_role",
		)
		if role
	]


@frappe.whitelist()
def get_approval_roles(doc: Document | frappe._dict, method: str | None = None):
	"""Every approval key doc needs: matching Role rule roles, then User Approval emails."""
	roles = [
		role for role in get_role_rule_roles(doc.doctype) if get_role_rule(doc.doctype, role).apply(doc)
	]
	user_approvers = frappe.get_all(
		"User Document Approval",
		filters=uda_filters(doc, satisfies_role=["is", "not set"]),
		pluck="approver",
	)
	roles.extend(user_approvers)
	if roles or not doctype_has_approval_rules(doc.doctype, approver_type="Role"):
		return roles

	fallback_role = frappe.get_cached_doc("Document Approval Settings").fallback_approver_role
	if not fallback_role:
		frappe.throw(
			_("No approvers found. Please set a fallback approver role in Document Approval Settings.")
		)
	return [fallback_role]


@frappe.whitelist()
def get_document_approvals(doc: Document | frappe._dict, method: str | None = None):
	"""Recorded approvals keyed like get_approval_roles: role, or approver email for User Approvals."""
	return frappe._dict(
		{
			row.approver if row.user_approval else row.approval_role: row.approver
			for row in frappe.get_all(
				"Document Approval",
				filters=uda_filters(doc),
				fields=["approver", "approval_role", "user_approval"],
			)
		}
	)


@frappe.whitelist()
def check_all_document_approvals(doc: Document, method: str | None = None, include_role=None):
	if method != "before_submit" and not include_role:
		return False
	approved = set(get_document_approvals(doc)) | {include_role}
	return all(role in approved for role in get_approval_roles(doc))


def validate_all_approvals_complete(doc: Document, method: str | None = None):
	if in_install_or_patch() or not doctype_has_approval_rules(doc.doctype):
		return
	if not get_approval_roles(doc):
		return
	if not check_all_document_approvals(doc, method=method or "before_submit"):
		frappe.throw(_("All approvers must approve this document before it can be finalized."))
