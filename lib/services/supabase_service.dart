import { createClient, SupabaseClient } from '@supabase/supabase-js';

export type StaffRole = 'staff' | 'supervisor' | 'manager' | 'admin';

export interface StaffUser {
  id: string;
  employee_id?: string;
  full_name: string;
  email?: string;
  role: StaffRole;
  branch?: string | null;
  department?: string | null;
  is_active?: boolean;
  created_at?: string;
}

export type StagedDocumentStatus = 'pending' | 'approved' | 'rejected';

export interface StagedDocument {
  id: string;
  title: string;
  doc_type?: string | null;
  file_url?: string | null;
  storage_path?: string | null;
  metadata?: Record<string, unknown> | null;
  status: StagedDocumentStatus;
  branch?: string | null;
  submitted_by: string;
  submitted_by_name?: string | null;
  reviewed_by?: string | null;
  reviewed_at?: string | null;
  review_notes?: string | null;
  created_at: string;
  updated_at?: string | null;
}

export interface StagedDocumentFilters {
  status?: StagedDocumentStatus | 'all';
  branch?: string;
  docType?: string;
  search?: string;
  limit?: number;
  offset?: number;
}

export interface DailyActivityLog {
  id?: string;
  staff_id: string;
  staff_name?: string;
  branch: string;
  activity_date: string; // YYYY-MM-DD
  category: string;
  description: string;
  deposit_amount?: number;
  target_amount?: number;
  status?: 'open' | 'completed' | 'pending_approval';
  metadata?: Record<string, unknown>;
  created_at?: string;
}

export interface ApprovalRequest {
  id: string;
  request_type: 'leave' | 'loan' | 'document' | 'expense' | 'plan_adjustment';
  requester_id: string;
  requester_name?: string;
  branch: string;
  summary: string;
  amount?: number | null;
  payload?: Record<string, unknown> | null;
  status: 'pending' | 'approved' | 'rejected';
  approver_id?: string | null;
  decision_notes?: string | null;
  decided_at?: string | null;
  created_at: string;
}

export interface BranchTask {
  id: string;
  title: string;
  description?: string | null;
  branch: string;
  assigned_to?: string | null;
  assigned_to_name?: string | null;
  created_by: string;
  due_date?: string | null;
  priority: 'low' | 'medium' | 'high' | 'urgent';
  status: 'todo' | 'in_progress' | 'done' | 'cancelled';
  created_at: string;
  updated_at?: string | null;
}

export interface CascadedPlanItem {
  id: string;
  parent_id?: string | null;
  level: 'strategic' | 'branch' | 'cso' | 'individual';
  branch: string;
  owner_id?: string | null;
  owner_name?: string | null;
  title: string;
  kpi_metric?: string | null;
  target_value?: number | null;
  current_value?: number | null;
  period_label?: string | null;
  status: 'on_track' | 'at_risk' | 'behind' | 'completed';
  created_at: string;
}

export interface AgpRecord {
  id: string;
  branch: string;
  period_key: string; // e.g., '2026-11' or 'Q4-2026'
  metric_name: string;
  agp_target: number;
  agp_actual: number;
  variance?: number;
  notes?: string | null;
  updated_by?: string | null;
  updated_at: string;
}

export interface ServiceResult<T> {
  data: T;
  error: string | null;
}

export interface PaginatedServiceResult<T> {
  data: T[];
  count: number;
  error: string | null;
}

export interface SupabaseServiceOptions {
  defaultPageSize?: number;
  maxPageSize?: number;
}

export class SupabaseService {
  private readonly supabase: SupabaseClient;
  private currentUser: StaffUser | null = null;
  private effectiveBranchOverride: string | null = null;
  private readonly defaultPageSize: number;
  private readonly maxPageSize: number;

  constructor(
    supabaseUrl: string,
    supabaseAnonKey: string,
    options: SupabaseServiceOptions = {}
  ) {
    this.supabase = createClient(supabaseUrl, supabaseAnonKey);
    this.defaultPageSize = options.defaultPageSize ?? 50;
    this.maxPageSize = options.maxPageSize ?? 200;
  }

  // ---------------------------------------------------------------------------
  // Session, Auth & Branch Context
  // ---------------------------------------------------------------------------

  getClient(): SupabaseClient {
    return this.supabase;
  }

  setCurrentUser(user: StaffUser | null): void {
    this.currentUser = user;
  }

  getCurrentUser(): StaffUser | null {
    return this.currentUser;
  }

  setEffectiveBranch(branch: string | null): void {
    this.effectiveBranchOverride = branch?.trim() || null;
  }

  getEffectiveBranch(): string | null {
    return this.effectiveBranchOverride ?? this.currentUser?.branch ?? null;
  }

  async signInWithEmail(
    email: string,
    password: string
  ): Promise<ServiceResult<StaffUser | null>> {
    try {
      const { data: authData, error: authError } =
        await this.supabase.auth.signInWithPassword({
          email: email.trim(),
          password,
        });

      if (authError || !authData.user) {
        return {
          data: null,
          error: authError?.message || 'Invalid email or password.',
        };
      }

      const profileResult = await this.fetchStaffProfileByAuthId(
        authData.user.id,
        authData.user.email ?? undefined
      );

      if (profileResult.error || !profileResult.data) {
        return {
          data: null,
          error: profileResult.error || 'Staff profile not found.',
        };
      }

      this.currentUser = profileResult.data;
      return { data: this.currentUser, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Unexpected sign-in error.';
      console.error('[SupabaseService.signInWithEmail] Exception:', err);
      return { data: null, error: message };
    }
  }

  async signOut(): Promise<ServiceResult<boolean>> {
    try {
      const { error } = await this.supabase.auth.signOut();
      this.currentUser = null;
      this.effectiveBranchOverride = null;

      if (error) {
        return { data: false, error: error.message };
      }
      return { data: true, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Unexpected sign-out error.';
      console.error('[SupabaseService.signOut] Exception:', err);
      return { data: false, error: message };
    }
  }

  async restoreSession(): Promise<ServiceResult<StaffUser | null>> {
    try {
      const { data, error } = await this.supabase.auth.getSession();
      if (error) {
        return { data: null, error: error.message };
      }

      const authUser = data.session?.user;
      if (!authUser) {
        this.currentUser = null;
        return { data: null, error: null };
      }

      const profile = await this.fetchStaffProfileByAuthId(
        authUser.id,
        authUser.email ?? undefined
      );

      if (profile.data) {
        this.currentUser = profile.data;
      }

      return profile;
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to restore session.';
      console.error('[SupabaseService.restoreSession] Exception:', err);
      return { data: null, error: message };
    }
  }

  async fetchStaffProfileByAuthId(
    userId: string,
    email?: string
  ): Promise<ServiceResult<StaffUser | null>> {
    try {
      let query = this.supabase.from('staff_users').select('*').limit(1);

      if (email) {
        query = query.or(`id.eq.${userId},email.eq.${email}`);
      } else {
        query = query.eq('id', userId);
      }

      const { data, error } = await query.maybeSingle();
      if (error) {
        return { data: null, error: error.message };
      }

      return { data: (data as StaffUser | null) ?? null, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Error loading staff profile.';
      console.error('[SupabaseService.fetchStaffProfileByAuthId] Exception:', err);
      return { data: null, error: message };
    }
  }

  protected _getBranchFilter(requestedBranch?: string): string | null {
    const user = this.currentUser;
    if (!user) {
      return requestedBranch?.trim() || this.effectiveBranchOverride || null;
    }

    if (user.role === 'admin') {
      return (
        requestedBranch?.trim() || this.effectiveBranchOverride || null
      );
    }

    // Non-admin staff/supervisors/managers stay scoped to their effective or assigned branch
    return this.effectiveBranchOverride || user.branch || null;
  }

  protected _canReviewOrApprove(): boolean {
    if (!this.currentUser) return false;
    return ['supervisor', 'manager', 'admin'].includes(this.currentUser.role);
  }

  private _sanitizeSearchTerm(term: string): string {
    return term.trim().replace(/[%_,()]/g, '');
  }

  private _normalizePagination(limit?: number, offset?: number): {
    safeLimit: number;
    safeOffset: number;
  } {
    const rawLimit = limit ?? this.defaultPageSize;
    const safeLimit = Math.max(1, Math.min(rawLimit, this.maxPageSize));
    const safeOffset = Math.max(0, offset ?? 0);
    return { safeLimit, safeOffset };
  }

  // ---------------------------------------------------------------------------
  // Staged Documents
  // ---------------------------------------------------------------------------

  async getStagedDocuments(
    filters: StagedDocumentFilters = {}
  ): Promise<PaginatedServiceResult<StagedDocument>> {
    const { status = 'pending', branch, docType, search, limit, offset } =
      filters;
    const { safeLimit, safeOffset } = this._normalizePagination(limit, offset);

    try {
      let query = this.supabase
        .from('staged_documents')
        .select('*', { count: 'exact' })
        .order('created_at', { ascending: false })
        .range(safeOffset, safeOffset + safeLimit - 1);

      if (status && status !== 'all') {
        query = query.eq('status', status);
      }

      if (docType) {
        query = query.eq('doc_type', docType);
      }

      if (search) {
        const cleanTerm = this._sanitizeSearchTerm(search);
        if (cleanTerm.length > 0) {
          query = query.or(
            `title.ilike.%${cleanTerm}%,submitted_by_name.ilike.%${cleanTerm}%`
          );
        }
      }

      const targetBranch = this._getBranchFilter(branch);
      if (targetBranch) {
        query = query.eq('branch', targetBranch);
      }

      const { data, error, count } = await query;

      if (error) {
        console.error('[SupabaseService.getStagedDocuments] Query error:', error);
        return {
          data: [],
          count: 0,
          error: error.message || 'Failed to load staged documents.',
        };
      }

      const rows = (data ?? []) as StagedDocument[];
      return {
        data: rows,
        count: count ?? rows.length,
        error: null,
      };
    } catch (err) {
      const message =
        err instanceof Error
          ? err.message
          : 'Unexpected error fetching staged documents.';
      console.error('[SupabaseService.getStagedDocuments] Exception:', err);
      return { data: [], count: 0, error: message };
    }
  }

  async stageDocument(input: {
    title: string;
    doc_type?: string | null;
    file_url?: string | null;
    storage_path?: string | null;
    metadata?: Record<string, unknown> | null;
    branch?: string | null;
  }): Promise<ServiceResult<StagedDocument | null>> {
    try {
      if (!this.currentUser) {
        return {
          data: null,
          error: 'You must be signed in to stage a document.',
        };
      }

      const title = input.title.trim();
      if (!title) {
        return { data: null, error: 'Document title is required.' };
      }

      const resolvedBranch =
        this._getBranchFilter(input.branch ?? undefined) ??
        input.branch ??
        null;

      const payload = {
        title,
        doc_type: input.doc_type ?? null,
        file_url: input.file_url ?? null,
        storage_path: input.storage_path ?? null,
        metadata: input.metadata ?? {},
        status: 'pending' as StagedDocumentStatus,
        branch: resolvedBranch,
        submitted_by: this.currentUser.id,
        submitted_by_name: this.currentUser.full_name,
      };

      const { data, error } = await this.supabase
        .from('staged_documents')
        .insert(payload)
        .select('*')
        .single();

      if (error) {
        console.error('[SupabaseService.stageDocument] Insert error:', error);
        return {
          data: null,
          error: error.message || 'Failed to stage document.',
        };
      }

      return { data: data as StagedDocument, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Unexpected error staging document.';
      console.error('[SupabaseService.stageDocument] Exception:', err);
      return { data: null, error: message };
    }
  }

  async reviewStagedDocument(
    documentId: string,
    decision: 'approved' | 'rejected',
    reviewNotes?: string
  ): Promise<ServiceResult<StagedDocument | null>> {
    try {
      if (!this.currentUser) {
        return {
          data: null,
          error: 'You must be signed in to review documents.',
        };
      }

      if (!this._canReviewOrApprove()) {
        return {
          data: null,
          error: 'Insufficient permissions to review staged documents.',
        };
      }

      if (!documentId) {
        return { data: null, error: 'Document ID is required.' };
      }

      const now = new Date().toISOString();
      let query = this.supabase
        .from('staged_documents')
        .update({
          status: decision,
          reviewed_by: this.currentUser.id,
          reviewed_at: now,
          review_notes: reviewNotes?.trim() || null,
          updated_at: now,
        })
        .eq('id', documentId);

      const targetBranch = this._getBranchFilter();
      if (targetBranch) {
        query = query.eq('branch', targetBranch);
      }

      const { data, error } = await query.select('*').single();

      if (error) {
        console.error(
          '[SupabaseService.reviewStagedDocument] Update error:',
          error
        );
        return {
          data: null,
          error: error.message || `Failed to mark document as ${decision}.`,
        };
      }

      return { data: data as StagedDocument, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Unexpected error reviewing document.';
      console.error('[SupabaseService.reviewStagedDocument] Exception:', err);
      return { data: null, error: message };
    }
  }

  async deleteStagedDocument(
    documentId: string
  ): Promise<ServiceResult<boolean>> {
    try {
      if (!this.currentUser) {
        return {
          data: false,
          error: 'You must be signed in to delete documents.',
        };
      }

      if (!documentId) {
        return { data: false, error: 'Document ID is required.' };
      }

      let query = this.supabase
        .from('staged_documents')
        .delete()
        .eq('id', documentId);

      if (!this._canReviewOrApprove()) {
        query = query.eq('submitted_by', this.currentUser.id);
      } else {
        const targetBranch = this._getBranchFilter();
        if (targetBranch) {
          query = query.eq('branch', targetBranch);
        }
      }

      const { error } = await query;

      if (error) {
        console.error(
          '[SupabaseService.deleteStagedDocument] Delete error:',
          error
        );
        return {
          data: false,
          error: error.message || 'Failed to delete staged document.',
        };
      }

      return { data: true, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Unexpected error deleting document.';
      console.error('[SupabaseService.deleteStagedDocument] Exception:', err);
      return { data: false, error: message };
    }
  }

  // ---------------------------------------------------------------------------
  // Daily Activity & Deposit / KPI Tracking
  // ---------------------------------------------------------------------------

  async getActivityLogs(options: {
    branch?: string;
    staffId?: string;
    dateFrom?: string;
    dateTo?: string;
    limit?: number;
    offset?: number;
  } = {}): Promise<PaginatedServiceResult<DailyActivityLog>> {
    const { branch, staffId, dateFrom, dateTo, limit, offset } = options;
    const { safeLimit, safeOffset } = this._normalizePagination(limit, offset);

    try {
      let query = this.supabase
        .from('daily_activity_logs')
        .select('*', { count: 'exact' })
        .order('activity_date', { ascending: false })
        .order('created_at', { ascending: false })
        .range(safeOffset, safeOffset + safeLimit - 1);

      const targetBranch = this._getBranchFilter(branch);
      if (targetBranch) {
        query = query.eq('branch', targetBranch);
      }

      if (staffId) {
        query = query.eq('staff_id', staffId);
      } else if (this.currentUser?.role === 'staff') {
        query = query.eq('staff_id', this.currentUser.id);
      }

      if (dateFrom) {
        query = query.gte('activity_date', dateFrom);
      }
      if (dateTo) {
        query = query.lte('activity_date', dateTo);
      }

      const { data, error, count } = await query;
      if (error) {
        return { data: [], count: 0, error: error.message };
      }

      const rows = (data ?? []) as DailyActivityLog[];
      return { data: rows, count: count ?? rows.length, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to load activity logs.';
      console.error('[SupabaseService.getActivityLogs] Exception:', err);
      return { data: [], count: 0, error: message };
    }
  }

  async logDailyActivity(
    entry: Omit<DailyActivityLog, 'id' | 'created_at'>
  ): Promise<ServiceResult<DailyActivityLog | null>> {
    try {
      if (!this.currentUser) {
        return {
          data: null,
          error: 'You must be signed in to log branch activity.',
        };
      }

      const resolvedBranch =
        this._getBranchFilter(entry.branch) ?? entry.branch;

      if (!resolvedBranch) {
        return { data: null, error: 'Branch is required for activity logs.' };
      }

      const payload: Omit<DailyActivityLog, 'id' | 'created_at'> = {
        ...entry,
        staff_id: entry.staff_id || this.currentUser.id,
        staff_name: entry.staff_name || this.currentUser.full_name,
        branch: resolvedBranch,
        status: entry.status ?? 'completed',
        metadata: entry.metadata ?? {},
      };

      const { data, error } = await this.supabase
        .from('daily_activity_logs')
        .insert(payload)
        .select('*')
        .single();

      if (error) {
        return { data: null, error: error.message };
      }

      return { data: data as DailyActivityLog, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to log daily activity.';
      console.error('[SupabaseService.logDailyActivity] Exception:', err);
      return { data: null, error: message };
    }
  }

  // ---------------------------------------------------------------------------
  // Approvals (Leaves, Loans, Adjustments)
  // ---------------------------------------------------------------------------

  async getApprovalRequests(options: {
    status?: ApprovalRequest['status'] | 'all';
    requestType?: ApprovalRequest['request_type'];
    branch?: string;
    limit?: number;
    offset?: number;
  } = {}): Promise<PaginatedServiceResult<ApprovalRequest>> {
    const { status = 'pending', requestType, branch, limit, offset } = options;
    const { safeLimit, safeOffset } = this._normalizePagination(limit, offset);

    try {
      let query = this.supabase
        .from('approval_requests')
        .select('*', { count: 'exact' })
        .order('created_at', { ascending: false })
        .range(safeOffset, safeOffset + safeLimit - 1);

      if (status && status !== 'all') {
        query = query.eq('status', status);
      }

      if (requestType) {
        query = query.eq('request_type', requestType);
      }

      const targetBranch = this._getBranchFilter(branch);
      if (targetBranch) {
        query = query.eq('branch', targetBranch);
      }

      const { data, error, count } = await query;
      if (error) {
        return { data: [], count: 0, error: error.message };
      }

      const rows = (data ?? []) as ApprovalRequest[];
      return { data: rows, count: count ?? rows.length, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to load approval requests.';
      console.error('[SupabaseService.getApprovalRequests] Exception:', err);
      return { data: [], count: 0, error: message };
    }
  }

  async decideApprovalRequest(
    requestId: string,
    decision: 'approved' | 'rejected',
    decisionNotes?: string
  ): Promise<ServiceResult<ApprovalRequest | null>> {
    try {
      if (!this.currentUser) {
        return { data: null, error: 'You must be signed in.' };
      }

      if (!this._canReviewOrApprove()) {
        return {
          data: null,
          error: 'Only supervisors, managers, or admins can approve requests.',
        };
      }

      const now = new Date().toISOString();
      let query = this.supabase
        .from('approval_requests')
        .update({
          status: decision,
          approver_id: this.currentUser.id,
          decision_notes: decisionNotes?.trim() || null,
          decided_at: now,
        })
        .eq('id', requestId);

      const targetBranch = this._getBranchFilter();
      if (targetBranch) {
        query = query.eq('branch', targetBranch);
      }

      const { data, error } = await query.select('*').single();
      if (error) {
        return { data: null, error: error.message };
      }

      return { data: data as ApprovalRequest, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to process approval.';
      console.error('[SupabaseService.decideApprovalRequest] Exception:', err);
      return { data: null, error: message };
    }
  }

  // ---------------------------------------------------------------------------
  // Branch Tasks
  // ---------------------------------------------------------------------------

  async getBranchTasks(options: {
    branch?: string;
    status?: BranchTask['status'] | 'all';
    assignedTo?: string;
    limit?: number;
    offset?: number;
  } = {}): Promise<PaginatedServiceResult<BranchTask>> {
    const { branch, status = 'all', assignedTo, limit, offset } = options;
    const { safeLimit, safeOffset } = this._normalizePagination(limit, offset);

    try {
      let query = this.supabase
        .from('branch_tasks')
        .select('*', { count: 'exact' })
        .order('created_at', { ascending: false })
        .range(safeOffset, safeOffset + safeLimit - 1);

      const targetBranch = this._getBranchFilter(branch);
      if (targetBranch) {
        query = query.eq('branch', targetBranch);
      }

      if (status && status !== 'all') {
        query = query.eq('status', status);
      }

      if (assignedTo) {
        query = query.eq('assigned_to', assignedTo);
      }

      const { data, error, count } = await query;
      if (error) {
        return { data: [], count: 0, error: error.message };
      }

      const rows = (data ?? []) as BranchTask[];
      return { data: rows, count: count ?? rows.length, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to load branch tasks.';
      console.error('[SupabaseService.getBranchTasks] Exception:', err);
      return { data: [], count: 0, error: message };
    }
  }

  async createBranchTask(input: {
    title: string;
    description?: string | null;
    branch?: string;
    assigned_to?: string | null;
    assigned_to_name?: string | null;
    due_date?: string | null;
    priority?: BranchTask['priority'];
  }): Promise<ServiceResult<BranchTask | null>> {
    try {
      if (!this.currentUser) {
        return { data: null, error: 'You must be signed in to create tasks.' };
      }

      const title = input.title.trim();
      if (!title) {
        return { data: null, error: 'Task title is required.' };
      }

      const resolvedBranch =
        this._getBranchFilter(input.branch) ?? input.branch ?? '';
      if (!resolvedBranch) {
        return { data: null, error: 'Branch is required to create a task.' };
      }

      const now = new Date().toISOString();
      const { data, error } = await this.supabase
        .from('branch_tasks')
        .insert({
          title,
          description: input.description?.trim() || null,
          branch: resolvedBranch,
          assigned_to: input.assigned_to ?? null,
          assigned_to_name: input.assigned_to_name ?? null,
          created_by: this.currentUser.id,
          due_date: input.due_date ?? null,
          priority: input.priority ?? 'medium',
          status: 'todo',
          created_at: now,
          updated_at: now,
        })
        .select('*')
        .single();

      if (error) {
        return { data: null, error: error.message };
      }

      return { data: data as BranchTask, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to create branch task.';
      console.error('[SupabaseService.createBranchTask] Exception:', err);
      return { data: null, error: message };
    }
  }

  // ---------------------------------------------------------------------------
  // Cascaded Plans (CSO / Branch / Individual) & AGP Tracking
  // ---------------------------------------------------------------------------

  async getCascadedPlans(options: {
    branch?: string;
    level?: CascadedPlanItem['level'];
    ownerId?: string;
    periodLabel?: string;
  } = {}): Promise<ServiceResult<CascadedPlanItem[]>> {
    const { branch, level, ownerId, periodLabel } = options;

    try {
      let query = this.supabase
        .from('cascaded_plans')
        .select('*')
        .order('created_at', { ascending: false });

      const targetBranch = this._getBranchFilter(branch);
      if (targetBranch) {
        query = query.eq('branch', targetBranch);
      }

      if (level) {
        query = query.eq('level', level);
      }
      if (ownerId) {
        query = query.eq('owner_id', ownerId);
      }
      if (periodLabel) {
        query = query.eq('period_label', periodLabel);
      }

      const { data, error } = await query;
      if (error) {
        return { data: [], error: error.message };
      }

      return { data: (data ?? []) as CascadedPlanItem[], error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to load cascaded plans.';
      console.error('[SupabaseService.getCascadedPlans] Exception:', err);
      return { data: [], error: message };
    }
  }

  async getAgpRecords(options: {
    branch?: string;
    periodKey?: string;
  } = {}): Promise<ServiceResult<AgpRecord[]>> {
    const { branch, periodKey } = options;

    try {
      let query = this.supabase
        .from('agp_records')
        .select('*')
        .order('updated_at', { ascending: false });

      const targetBranch = this._getBranchFilter(branch);
      if (targetBranch) {
        query = query.eq('branch', targetBranch);
      }

      if (periodKey) {
        query = query.eq('period_key', periodKey);
      }

      const { data, error } = await query;
      if (error) {
        return { data: [], error: error.message };
      }

      return { data: (data ?? []) as AgpRecord[], error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to load AGP records.';
      console.error('[SupabaseService.getAgpRecords] Exception:', err);
      return { data: [], error: message };
    }
  }

  async upsertAgpRecord(input: {
    branch?: string;
    period_key: string;
    metric_name: string;
    agp_target: number;
    agp_actual: number;
    notes?: string | null;
  }): Promise<ServiceResult<AgpRecord | null>> {
    try {
      if (!this.currentUser) {
        return { data: null, error: 'You must be signed in to update AGP.' };
      }

      const resolvedBranch =
        this._getBranchFilter(input.branch) ?? input.branch ?? '';
      if (!resolvedBranch) {
        return { data: null, error: 'Branch is required for AGP records.' };
      }

      const variance = input.agp_actual - input.agp_target;
      const payload = {
        branch: resolvedBranch,
        period_key: input.period_key.trim(),
        metric_name: input.metric_name.trim(),
        agp_target: input.agp_target,
        agp_actual: input.agp_actual,
        variance,
        notes: input.notes?.trim() || null,
        updated_by: this.currentUser.id,
        updated_at: new Date().toISOString(),
      };

      const { data, error } = await this.supabase
        .from('agp_records')
        .upsert(payload, { onConflict: 'branch,period_key,metric_name' })
        .select('*')
        .single();

      if (error) {
        return { data: null, error: error.message };
      }

      return { data: data as AgpRecord, error: null };
    } catch (err) {
      const message =
        err instanceof Error ? err.message : 'Failed to save AGP record.';
      console.error('[SupabaseService.upsertAgpRecord] Exception:', err);
      return { data: null, error: message };
    }
  }
}
