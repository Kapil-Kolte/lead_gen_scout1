export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[];

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "17.2";
  };
  public: {
    Tables: {
      alerts: {
        Row: {
          channel: string;
          created_at: string;
          dedupe_key: string;
          id: string;
          kind: string;
          lead_id: string | null;
          opportunity_id: string | null;
          payload_summary: string | null;
          provider_message_id: string | null;
          sent_at: string | null;
          skip_reason: string | null;
          status: string;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          channel: string;
          created_at?: string;
          dedupe_key: string;
          id?: string;
          kind: string;
          lead_id?: string | null;
          opportunity_id?: string | null;
          payload_summary?: string | null;
          provider_message_id?: string | null;
          sent_at?: string | null;
          skip_reason?: string | null;
          status: string;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          channel?: string;
          created_at?: string;
          dedupe_key?: string;
          id?: string;
          kind?: string;
          lead_id?: string | null;
          opportunity_id?: string | null;
          payload_summary?: string | null;
          provider_message_id?: string | null;
          sent_at?: string | null;
          skip_reason?: string | null;
          status?: string;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "alerts_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "alerts_opportunity_id_user_id_fkey";
            columns: ["opportunity_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "opportunities";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      contacts: {
        Row: {
          confidence: number | null;
          created_at: string;
          email: string | null;
          email_kind: string | null;
          email_status: string;
          found_via: string | null;
          id: string;
          lead_id: string;
          linkedin_url: string | null;
          name: string | null;
          phone: string | null;
          role: string | null;
          source_url: string;
          updated_at: string;
          user_id: string;
          verified_at: string | null;
          whatsapp: string | null;
        };
        ComputedFields: never;
        Insert: {
          confidence?: number | null;
          created_at?: string;
          email?: string | null;
          email_kind?: string | null;
          email_status?: string;
          found_via?: string | null;
          id?: string;
          lead_id: string;
          linkedin_url?: string | null;
          name?: string | null;
          phone?: string | null;
          role?: string | null;
          source_url: string;
          updated_at?: string;
          user_id?: string;
          verified_at?: string | null;
          whatsapp?: string | null;
        };
        Update: {
          confidence?: number | null;
          created_at?: string;
          email?: string | null;
          email_kind?: string | null;
          email_status?: string;
          found_via?: string | null;
          id?: string;
          lead_id?: string;
          linkedin_url?: string | null;
          name?: string | null;
          phone?: string | null;
          role?: string | null;
          source_url?: string;
          updated_at?: string;
          user_id?: string;
          verified_at?: string | null;
          whatsapp?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "contacts_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      do_not_contact: {
        Row: {
          created_at: string;
          id: string;
          kind: string;
          reason: string | null;
          updated_at: string;
          user_id: string;
          value: string;
        };
        ComputedFields: never;
        Insert: {
          created_at?: string;
          id?: string;
          kind: string;
          reason?: string | null;
          updated_at?: string;
          user_id?: string;
          value: string;
        };
        Update: {
          created_at?: string;
          id?: string;
          kind?: string;
          reason?: string | null;
          updated_at?: string;
          user_id?: string;
          value?: string;
        };
        Relationships: [];
      };
      drafts: {
        Row: {
          approved_at: string | null;
          body: string;
          channel: string;
          contact_id: string | null;
          created_at: string;
          id: string;
          lead_id: string;
          model: string | null;
          opportunity_id: string | null;
          run_id: string | null;
          status: string;
          subject: string | null;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          approved_at?: string | null;
          body: string;
          channel: string;
          contact_id?: string | null;
          created_at?: string;
          id?: string;
          lead_id: string;
          model?: string | null;
          opportunity_id?: string | null;
          run_id?: string | null;
          status?: string;
          subject?: string | null;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          approved_at?: string | null;
          body?: string;
          channel?: string;
          contact_id?: string | null;
          created_at?: string;
          id?: string;
          lead_id?: string;
          model?: string | null;
          opportunity_id?: string | null;
          run_id?: string | null;
          status?: string;
          subject?: string | null;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "drafts_contact_id_user_id_fkey";
            columns: ["contact_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "contacts";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "drafts_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "drafts_opportunity_id_user_id_fkey";
            columns: ["opportunity_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "opportunities";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "drafts_run_id_user_id_fkey";
            columns: ["run_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "runs";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      feedback: {
        Row: {
          alert_id: string | null;
          channel: string;
          comment: string | null;
          created_at: string;
          draft_id: string | null;
          id: string;
          lead_id: string | null;
          opportunity_id: string | null;
          rating: string;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          alert_id?: string | null;
          channel: string;
          comment?: string | null;
          created_at?: string;
          draft_id?: string | null;
          id?: string;
          lead_id?: string | null;
          opportunity_id?: string | null;
          rating: string;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          alert_id?: string | null;
          channel?: string;
          comment?: string | null;
          created_at?: string;
          draft_id?: string | null;
          id?: string;
          lead_id?: string | null;
          opportunity_id?: string | null;
          rating?: string;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "feedback_alert_id_user_id_fkey";
            columns: ["alert_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "alerts";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "feedback_draft_id_user_id_fkey";
            columns: ["draft_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "drafts";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "feedback_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "feedback_opportunity_id_user_id_fkey";
            columns: ["opportunity_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "opportunities";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      jobs: {
        Row: {
          attempts: number;
          created_at: string;
          id: string;
          kind: string;
          last_error: string | null;
          lead_id: string | null;
          locked_at: string | null;
          max_attempts: number;
          payload: NonNullable<Json>;
          run_after: string;
          run_id: string | null;
          status: string;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          attempts?: number;
          created_at?: string;
          id?: string;
          kind: string;
          last_error?: string | null;
          lead_id?: string | null;
          locked_at?: string | null;
          max_attempts?: number;
          payload?: NonNullable<Json>;
          run_after?: string;
          run_id?: string | null;
          status?: string;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          attempts?: number;
          created_at?: string;
          id?: string;
          kind?: string;
          last_error?: string | null;
          lead_id?: string | null;
          locked_at?: string | null;
          max_attempts?: number;
          payload?: NonNullable<Json>;
          run_after?: string;
          run_id?: string | null;
          status?: string;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "jobs_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "jobs_run_id_user_id_fkey";
            columns: ["run_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "runs";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      leads: {
        Row: {
          address: string | null;
          category: string | null;
          city: string | null;
          country: string | null;
          created_at: string;
          domain: string | null;
          emails: string[];
          founder_linkedin_url: string | null;
          founder_name: string | null;
          id: string;
          instagram_url: string | null;
          linkedin_url: string | null;
          name: string;
          niche: string | null;
          notes: string | null;
          phones: string[];
          place_id: string | null;
          rating: number | null;
          reviews_count: number | null;
          score_total: number | null;
          source: string;
          source_url: string | null;
          status: string;
          tier: string | null;
          updated_at: string;
          user_id: string;
          website: string | null;
        };
        ComputedFields: never;
        Insert: {
          address?: string | null;
          category?: string | null;
          city?: string | null;
          country?: string | null;
          created_at?: string;
          domain?: string | null;
          emails?: string[];
          founder_linkedin_url?: string | null;
          founder_name?: string | null;
          id?: string;
          instagram_url?: string | null;
          linkedin_url?: string | null;
          name: string;
          niche?: string | null;
          notes?: string | null;
          phones?: string[];
          place_id?: string | null;
          rating?: number | null;
          reviews_count?: number | null;
          score_total?: number | null;
          source: string;
          source_url?: string | null;
          status?: string;
          tier?: string | null;
          updated_at?: string;
          user_id?: string;
          website?: string | null;
        };
        Update: {
          address?: string | null;
          category?: string | null;
          city?: string | null;
          country?: string | null;
          created_at?: string;
          domain?: string | null;
          emails?: string[];
          founder_linkedin_url?: string | null;
          founder_name?: string | null;
          id?: string;
          instagram_url?: string | null;
          linkedin_url?: string | null;
          name?: string;
          niche?: string | null;
          notes?: string | null;
          phones?: string[];
          place_id?: string | null;
          rating?: number | null;
          reviews_count?: number | null;
          score_total?: number | null;
          source?: string;
          source_url?: string | null;
          status?: string;
          tier?: string | null;
          updated_at?: string;
          user_id?: string;
          website?: string | null;
        };
        Relationships: [];
      };
      opportunities: {
        Row: {
          budget_amount: number | null;
          budget_currency: string | null;
          budget_usd_equivalent: number | null;
          business_name: string | null;
          classification: NonNullable<Json>;
          country: string | null;
          created_at: string;
          excerpt: string | null;
          external_id: string;
          id: string;
          lead_id: string | null;
          match_score: number | null;
          posted_at: string | null;
          reason: string | null;
          service: string | null;
          source: string;
          status: string;
          summary: string | null;
          title: string;
          updated_at: string;
          urgency: string | null;
          url: string;
          user_id: string;
          website: string | null;
        };
        ComputedFields: never;
        Insert: {
          budget_amount?: number | null;
          budget_currency?: string | null;
          budget_usd_equivalent?: number | null;
          business_name?: string | null;
          classification?: NonNullable<Json>;
          country?: string | null;
          created_at?: string;
          excerpt?: string | null;
          external_id: string;
          id?: string;
          lead_id?: string | null;
          match_score?: number | null;
          posted_at?: string | null;
          reason?: string | null;
          service?: string | null;
          source: string;
          status?: string;
          summary?: string | null;
          title: string;
          updated_at?: string;
          urgency?: string | null;
          url: string;
          user_id?: string;
          website?: string | null;
        };
        Update: {
          budget_amount?: number | null;
          budget_currency?: string | null;
          budget_usd_equivalent?: number | null;
          business_name?: string | null;
          classification?: NonNullable<Json>;
          country?: string | null;
          created_at?: string;
          excerpt?: string | null;
          external_id?: string;
          id?: string;
          lead_id?: string | null;
          match_score?: number | null;
          posted_at?: string | null;
          reason?: string | null;
          service?: string | null;
          source?: string;
          status?: string;
          summary?: string | null;
          title?: string;
          updated_at?: string;
          urgency?: string | null;
          url?: string;
          user_id?: string;
          website?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "opportunities_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      profiles: {
        Row: {
          alert_threshold: number;
          base_currency: string;
          caps: NonNullable<Json>;
          cities: string[];
          countries: string[];
          created_at: string;
          daily_cost_cap_usd: number;
          digest_email: string | null;
          digest_hour: number;
          display_name: string | null;
          email: string | null;
          email_digest_enabled: boolean;
          excluded_chains: boolean;
          industries: string[];
          keywords: string[];
          languages: string[];
          min_budget_amount: number | null;
          min_budget_currency: string | null;
          min_budget_usd_equivalent: number | null;
          missions: NonNullable<Json>;
          offer: string | null;
          services: string[];
          subreddits: string[];
          telegram_chat_id: string | null;
          telegram_enabled: boolean;
          timezone: string;
          updated_at: string;
          user_id: string;
          whatsapp_enabled: boolean;
          whatsapp_to: string | null;
        };
        ComputedFields: never;
        Insert: {
          alert_threshold?: number;
          base_currency?: string;
          caps?: NonNullable<Json>;
          cities?: string[];
          countries?: string[];
          created_at?: string;
          daily_cost_cap_usd?: number;
          digest_email?: string | null;
          digest_hour?: number;
          display_name?: string | null;
          email?: string | null;
          email_digest_enabled?: boolean;
          excluded_chains?: boolean;
          industries?: string[];
          keywords?: string[];
          languages?: string[];
          min_budget_amount?: number | null;
          min_budget_currency?: string | null;
          min_budget_usd_equivalent?: number | null;
          missions?: NonNullable<Json>;
          offer?: string | null;
          services?: string[];
          subreddits?: string[];
          telegram_chat_id?: string | null;
          telegram_enabled?: boolean;
          timezone?: string;
          updated_at?: string;
          user_id?: string;
          whatsapp_enabled?: boolean;
          whatsapp_to?: string | null;
        };
        Update: {
          alert_threshold?: number;
          base_currency?: string;
          caps?: NonNullable<Json>;
          cities?: string[];
          countries?: string[];
          created_at?: string;
          daily_cost_cap_usd?: number;
          digest_email?: string | null;
          digest_hour?: number;
          display_name?: string | null;
          email?: string | null;
          email_digest_enabled?: boolean;
          excluded_chains?: boolean;
          industries?: string[];
          keywords?: string[];
          languages?: string[];
          min_budget_amount?: number | null;
          min_budget_currency?: string | null;
          min_budget_usd_equivalent?: number | null;
          missions?: NonNullable<Json>;
          offer?: string | null;
          services?: string[];
          subreddits?: string[];
          telegram_chat_id?: string | null;
          telegram_enabled?: boolean;
          timezone?: string;
          updated_at?: string;
          user_id?: string;
          whatsapp_enabled?: boolean;
          whatsapp_to?: string | null;
        };
        Relationships: [];
      };
      review_items: {
        Row: {
          created_at: string;
          decided_at: string | null;
          draft_id: string | null;
          id: string;
          kind: string;
          lead_id: string | null;
          note: string | null;
          opportunity_id: string | null;
          status: string;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          created_at?: string;
          decided_at?: string | null;
          draft_id?: string | null;
          id?: string;
          kind: string;
          lead_id?: string | null;
          note?: string | null;
          opportunity_id?: string | null;
          status?: string;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          created_at?: string;
          decided_at?: string | null;
          draft_id?: string | null;
          id?: string;
          kind?: string;
          lead_id?: string | null;
          note?: string | null;
          opportunity_id?: string | null;
          status?: string;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "review_items_draft_id_user_id_fkey";
            columns: ["draft_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "drafts";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "review_items_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "review_items_opportunity_id_user_id_fkey";
            columns: ["opportunity_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "opportunities";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      run_steps: {
        Row: {
          cache_read_tokens: number;
          cost_amount: number;
          cost_currency: string;
          cost_usd_equivalent: number;
          created_at: string;
          credits: number;
          duration_ms: number | null;
          endpoint: string | null;
          error: string | null;
          finished_at: string | null;
          id: string;
          run_id: string;
          seq: number;
          started_at: string;
          status: string;
          tokens_in: number;
          tokens_out: number;
          tool: string;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          cache_read_tokens?: number;
          cost_amount?: number;
          cost_currency?: string;
          cost_usd_equivalent?: number;
          created_at?: string;
          credits?: number;
          duration_ms?: number | null;
          endpoint?: string | null;
          error?: string | null;
          finished_at?: string | null;
          id?: string;
          run_id: string;
          seq: number;
          started_at?: string;
          status?: string;
          tokens_in?: number;
          tokens_out?: number;
          tool: string;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          cache_read_tokens?: number;
          cost_amount?: number;
          cost_currency?: string;
          cost_usd_equivalent?: number;
          created_at?: string;
          credits?: number;
          duration_ms?: number | null;
          endpoint?: string | null;
          error?: string | null;
          finished_at?: string | null;
          id?: string;
          run_id?: string;
          seq?: number;
          started_at?: string;
          status?: string;
          tokens_in?: number;
          tokens_out?: number;
          tool?: string;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "run_steps_run_id_user_id_fkey";
            columns: ["run_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "runs";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      runs: {
        Row: {
          capped: boolean;
          cost_amount: number;
          cost_cap_amount: number | null;
          cost_cap_currency: string | null;
          cost_cap_usd_equivalent: number | null;
          cost_currency: string;
          cost_usd_equivalent: number;
          created_at: string;
          error: string | null;
          finished_at: string | null;
          id: string;
          mission: string;
          started_at: string | null;
          stats: NonNullable<Json>;
          status: string;
          trigger: string;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          capped?: boolean;
          cost_amount?: number;
          cost_cap_amount?: number | null;
          cost_cap_currency?: string | null;
          cost_cap_usd_equivalent?: number | null;
          cost_currency?: string;
          cost_usd_equivalent?: number;
          created_at?: string;
          error?: string | null;
          finished_at?: string | null;
          id?: string;
          mission: string;
          started_at?: string | null;
          stats?: NonNullable<Json>;
          status?: string;
          trigger?: string;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          capped?: boolean;
          cost_amount?: number;
          cost_cap_amount?: number | null;
          cost_cap_currency?: string | null;
          cost_cap_usd_equivalent?: number | null;
          cost_currency?: string;
          cost_usd_equivalent?: number;
          created_at?: string;
          error?: string | null;
          finished_at?: string | null;
          id?: string;
          mission?: string;
          started_at?: string | null;
          stats?: NonNullable<Json>;
          status?: string;
          trigger?: string;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [];
      };
      scores: {
        Row: {
          assessed_at: string;
          can_pay: number;
          cost_amount: number | null;
          cost_currency: string | null;
          cost_usd_equivalent: number | null;
          created_at: string;
          evidence: NonNullable<Json>;
          fit: number;
          id: string;
          lead_id: string;
          model: string | null;
          need: number;
          reachable: number;
          run_id: string | null;
          summary: string | null;
          tier: string | null;
          total: number | null;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          assessed_at?: string;
          can_pay: number;
          cost_amount?: number | null;
          cost_currency?: string | null;
          cost_usd_equivalent?: number | null;
          created_at?: string;
          evidence?: NonNullable<Json>;
          fit: number;
          id?: string;
          lead_id: string;
          model?: string | null;
          need: number;
          reachable: number;
          run_id?: string | null;
          summary?: string | null;
          tier?: never;
          total?: never;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          assessed_at?: string;
          can_pay?: number;
          cost_amount?: number | null;
          cost_currency?: string | null;
          cost_usd_equivalent?: number | null;
          created_at?: string;
          evidence?: NonNullable<Json>;
          fit?: number;
          id?: string;
          lead_id?: string;
          model?: string | null;
          need?: number;
          reachable?: number;
          run_id?: string | null;
          summary?: string | null;
          tier?: never;
          total?: never;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "scores_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "scores_run_id_user_id_fkey";
            columns: ["run_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "runs";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
      seen_items: {
        Row: {
          created_at: string;
          external_id: string;
          first_seen_at: string;
          id: string;
          last_seen_at: string;
          outcome: string;
          source: string;
          updated_at: string;
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          created_at?: string;
          external_id: string;
          first_seen_at?: string;
          id?: string;
          last_seen_at?: string;
          outcome?: string;
          source: string;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          created_at?: string;
          external_id?: string;
          first_seen_at?: string;
          id?: string;
          last_seen_at?: string;
          outcome?: string;
          source?: string;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [];
      };
      signals: {
        Row: {
          captured_at: string;
          created_at: string;
          fact: string;
          id: string;
          kind: string;
          lead_id: string;
          opportunity_id: string | null;
          snippet: string | null;
          source_url: string;
          updated_at: string;
          user_id: string;
          value: Json | null;
        };
        ComputedFields: never;
        Insert: {
          captured_at?: string;
          created_at?: string;
          fact: string;
          id?: string;
          kind: string;
          lead_id: string;
          opportunity_id?: string | null;
          snippet?: string | null;
          source_url: string;
          updated_at?: string;
          user_id?: string;
          value?: Json | null;
        };
        Update: {
          captured_at?: string;
          created_at?: string;
          fact?: string;
          id?: string;
          kind?: string;
          lead_id?: string;
          opportunity_id?: string | null;
          snippet?: string | null;
          source_url?: string;
          updated_at?: string;
          user_id?: string;
          value?: Json | null;
        };
        Relationships: [
          {
            foreignKeyName: "signals_lead_id_user_id_fkey";
            columns: ["lead_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id", "user_id"];
          },
          {
            foreignKeyName: "signals_opportunity_id_user_id_fkey";
            columns: ["opportunity_id", "user_id"];
            isOneToOne: false;
            referencedRelation: "opportunities";
            referencedColumns: ["id", "user_id"];
          },
        ];
      };
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      daily_cost_usd: {
        Args: { p_day?: string; p_user: string };
        Returns: number;
      };
    };
    Enums: {
      [_ in never]: never;
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
};

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">;

type DefaultSchema = DatabaseWithoutInternals[Extract<
  keyof Database,
  "public"
>];

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R;
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R;
      }
      ? R
      : never
    : never;

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    keyof DefaultSchema["Tables"] | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I;
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I;
      }
      ? I
      : never
    : never;

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    keyof DefaultSchema["Tables"] | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U;
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U;
      }
      ? U
      : never
    : never;

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    keyof DefaultSchema["Enums"] | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never;

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never;

export const Constants = {
  public: {
    Enums: {},
  },
} as const;
