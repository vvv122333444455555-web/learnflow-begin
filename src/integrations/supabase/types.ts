export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.17"
  }
  public: {
    Tables: {
      ai_chat_messages: {
        Row: {
          content: string
          created_at: string
          id: string
          role: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          content: string
          created_at?: string
          id?: string
          role: string
          user_id: string
        }
        Update: {
          content?: string
          created_at?: string
          id?: string
          role?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "ai_chat_messages_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      class_members: {
        Row: {
          class_id: string
          created_at: string
          id: string
          student_id: string
        }
        ComputedFields: never
        Insert: {
          class_id: string
          created_at?: string
          id?: string
          student_id: string
        }
        Update: {
          class_id?: string
          created_at?: string
          id?: string
          student_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "class_members_class_id_fkey"
            columns: ["class_id"]
            isOneToOne: false
            referencedRelation: "classes"
            referencedColumns: ["id"]
          },
        ]
      }
      classes: {
        Row: {
          created_at: string
          id: string
          language: string | null
          level: string | null
          name: string
          teacher_id: string
          track: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          language?: string | null
          level?: string | null
          name: string
          teacher_id: string
          track?: string | null
          updated_at?: string
        }
        Update: {
          created_at?: string
          id?: string
          language?: string | null
          level?: string | null
          name?: string
          teacher_id?: string
          track?: string | null
          updated_at?: string
        }
        Relationships: []
      }
      complimentary_grants: {
        Row: {
          created_at: string
          days: number
          granted_by: string
          id: string
          plan: string
          reason: string | null
          user_id: string
          valid_until: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          days: number
          granted_by: string
          id?: string
          plan: string
          reason?: string | null
          user_id: string
          valid_until: string
        }
        Update: {
          created_at?: string
          days?: number
          granted_by?: string
          id?: string
          plan?: string
          reason?: string | null
          user_id?: string
          valid_until?: string
        }
        Relationships: []
      }
      course_units: {
        Row: {
          course_id: string
          description: string
          id: string
          number: number
          title: string
        }
        ComputedFields: never
        Insert: {
          course_id: string
          description?: string
          id?: string
          number: number
          title: string
        }
        Update: {
          course_id?: string
          description?: string
          id?: string
          number?: number
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "course_units_course_id_fkey"
            columns: ["course_id"]
            isOneToOne: false
            referencedRelation: "courses"
            referencedColumns: ["id"]
          },
        ]
      }
      courses: {
        Row: {
          created_at: string
          description: string | null
          duration_weeks: number
          id: string
          is_active: boolean
          language_id: string
          lessons_count: number
          level: string
          price: number
          title: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          description?: string | null
          duration_weeks?: number
          id?: string
          is_active?: boolean
          language_id: string
          lessons_count?: number
          level: string
          price?: number
          title: string
        }
        Update: {
          created_at?: string
          description?: string | null
          duration_weeks?: number
          id?: string
          is_active?: boolean
          language_id?: string
          lessons_count?: number
          level?: string
          price?: number
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "courses_language_id_fkey"
            columns: ["language_id"]
            isOneToOne: false
            referencedRelation: "languages"
            referencedColumns: ["id"]
          },
        ]
      }
      enrollments: {
        Row: {
          completed_lessons: number
          course_id: string
          created_at: string
          id: string
          progress: number
          status: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          completed_lessons?: number
          course_id: string
          created_at?: string
          id?: string
          progress?: number
          status?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          completed_lessons?: number
          course_id?: string
          created_at?: string
          id?: string
          progress?: number
          status?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "enrollments_course_id_fkey"
            columns: ["course_id"]
            isOneToOne: false
            referencedRelation: "courses"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_assignments: {
        Row: {
          created_at: string
          due_at: string | null
          exercise_id: string
          id: string
          target_id: string
          target_type: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          due_at?: string | null
          exercise_id: string
          id?: string
          target_id: string
          target_type: string
        }
        Update: {
          created_at?: string
          due_at?: string | null
          exercise_id?: string
          id?: string
          target_id?: string
          target_type?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_assignments_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_collections: {
        Row: {
          created_at: string
          description: string | null
          id: string
          language: string
          level: string
          title: string
          topic: string | null
          track: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          description?: string | null
          id?: string
          language: string
          level: string
          title: string
          topic?: string | null
          track: string
        }
        Update: {
          created_at?: string
          description?: string | null
          id?: string
          language?: string
          level?: string
          title?: string
          topic?: string | null
          track?: string
        }
        Relationships: []
      }
      exercise_submissions: {
        Row: {
          answers: NonNullable<Json>
          attempt_number: number
          exercise_id: string
          id: string
          max_score: number
          score: number
          student_id: string
          submitted_at: string
          teacher_feedback: string | null
          time_taken_seconds: number | null
        }
        ComputedFields: never
        Insert: {
          answers?: NonNullable<Json>
          attempt_number?: number
          exercise_id: string
          id?: string
          max_score?: number
          score?: number
          student_id: string
          submitted_at?: string
          teacher_feedback?: string | null
          time_taken_seconds?: number | null
        }
        Update: {
          answers?: NonNullable<Json>
          attempt_number?: number
          exercise_id?: string
          id?: string
          max_score?: number
          score?: number
          student_id?: string
          submitted_at?: string
          teacher_feedback?: string | null
          time_taken_seconds?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "exercise_submissions_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_templates: {
        Row: {
          collection_id: string
          content: NonNullable<Json>
          created_at: string
          id: string
          title: string
          type: string
          video_url: string | null
        }
        ComputedFields: never
        Insert: {
          collection_id: string
          content: NonNullable<Json>
          created_at?: string
          id?: string
          title: string
          type: string
          video_url?: string | null
        }
        Update: {
          collection_id?: string
          content?: NonNullable<Json>
          created_at?: string
          id?: string
          title?: string
          type?: string
          video_url?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "exercise_templates_collection_id_fkey"
            columns: ["collection_id"]
            isOneToOne: false
            referencedRelation: "exercise_collections"
            referencedColumns: ["id"]
          },
        ]
      }
      exercises: {
        Row: {
          content: NonNullable<Json>
          created_at: string
          id: string
          max_attempts: number
          published: boolean
          target_grade: string | null
          target_language: string | null
          target_level: string | null
          target_module: string | null
          target_term: string | null
          target_track: string | null
          teacher_id: string
          time_limit_sec: number | null
          title: string
          type: string
          unit_lesson_id: string | null
          updated_at: string
          video_url: string | null
          visibility: string
        }
        ComputedFields: never
        Insert: {
          content?: NonNullable<Json>
          created_at?: string
          id?: string
          max_attempts?: number
          published?: boolean
          target_grade?: string | null
          target_language?: string | null
          target_level?: string | null
          target_module?: string | null
          target_term?: string | null
          target_track?: string | null
          teacher_id: string
          time_limit_sec?: number | null
          title: string
          type: string
          unit_lesson_id?: string | null
          updated_at?: string
          video_url?: string | null
          visibility?: string
        }
        Update: {
          content?: NonNullable<Json>
          created_at?: string
          id?: string
          max_attempts?: number
          published?: boolean
          target_grade?: string | null
          target_language?: string | null
          target_level?: string | null
          target_module?: string | null
          target_term?: string | null
          target_track?: string | null
          teacher_id?: string
          time_limit_sec?: number | null
          title?: string
          type?: string
          unit_lesson_id?: string | null
          updated_at?: string
          video_url?: string | null
          visibility?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercises_unit_lesson_id_fkey"
            columns: ["unit_lesson_id"]
            isOneToOne: false
            referencedRelation: "unit_lessons"
            referencedColumns: ["id"]
          },
        ]
      }
      invoices: {
        Row: {
          amount: number
          created_at: string
          currency: string
          id: string
          plan: string
          provider: string
          provider_ref: string
          status: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          created_at?: string
          currency?: string
          id?: string
          plan: string
          provider?: string
          provider_ref: string
          status?: string
          user_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          currency?: string
          id?: string
          plan?: string
          provider?: string
          provider_ref?: string
          status?: string
          user_id?: string
        }
        Relationships: []
      }
      languages: {
        Row: {
          code: string
          created_at: string
          flag: string | null
          id: string
          name: string
        }
        ComputedFields: never
        Insert: {
          code: string
          created_at?: string
          flag?: string | null
          id?: string
          name: string
        }
        Update: {
          code?: string
          created_at?: string
          flag?: string | null
          id?: string
          name?: string
        }
        Relationships: []
      }
      lets_eat_import_staging: {
        Row: {
          payload: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          payload: NonNullable<Json>
        }
        Update: {
          payload?: NonNullable<Json>
        }
        Relationships: []
      }
      live_sessions: {
        Row: {
          created_at: string
          duration_minutes: number
          id: string
          notes: string | null
          scheduled_at: string
          status: string
          student_id: string
          teacher_id: string
          updated_at: string
          zoom_link: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          duration_minutes?: number
          id?: string
          notes?: string | null
          scheduled_at: string
          status?: string
          student_id: string
          teacher_id: string
          updated_at?: string
          zoom_link?: string
        }
        Update: {
          created_at?: string
          duration_minutes?: number
          id?: string
          notes?: string | null
          scheduled_at?: string
          status?: string
          student_id?: string
          teacher_id?: string
          updated_at?: string
          zoom_link?: string
        }
        Relationships: []
      }
      messages: {
        Row: {
          body: string
          created_at: string
          id: string
          read_at: string | null
          recipient_id: string
          sender_id: string
        }
        ComputedFields: never
        Insert: {
          body: string
          created_at?: string
          id?: string
          read_at?: string | null
          recipient_id: string
          sender_id: string
        }
        Update: {
          body?: string
          created_at?: string
          id?: string
          read_at?: string | null
          recipient_id?: string
          sender_id?: string
        }
        Relationships: []
      }
      notifications: {
        Row: {
          body: string | null
          created_at: string
          id: string
          link: string | null
          payload: Json | null
          read_at: string | null
          title: string
          type: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          body?: string | null
          created_at?: string
          id?: string
          link?: string | null
          payload?: Json | null
          read_at?: string | null
          title: string
          type: string
          user_id: string
        }
        Update: {
          body?: string | null
          created_at?: string
          id?: string
          link?: string | null
          payload?: Json | null
          read_at?: string | null
          title?: string
          type?: string
          user_id?: string
        }
        Relationships: []
      }
      profiles: {
        Row: {
          account_type: string
          avatar_url: string | null
          badges: NonNullable<Json>
          basic_subscription_until: string | null
          bio: string | null
          cefr_level: string | null
          created_at: string
          email: string | null
          full_name: string | null
          has_basic_subscription: boolean
          id: string
          is_premium: boolean
          kid_age: number | null
          kid_name: string | null
          learning_goal: string | null
          level: string | null
          parent_id: string | null
          parental_consent_at: string | null
          phone: string | null
          points: number
          premium_until: string | null
          school_grade: string | null
          school_name: string | null
          specialty_language: string | null
          teacher_profile_completed: boolean
          track: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          account_type?: string
          avatar_url?: string | null
          badges?: NonNullable<Json>
          basic_subscription_until?: string | null
          bio?: string | null
          cefr_level?: string | null
          created_at?: string
          email?: string | null
          full_name?: string | null
          has_basic_subscription?: boolean
          id: string
          is_premium?: boolean
          kid_age?: number | null
          kid_name?: string | null
          learning_goal?: string | null
          level?: string | null
          parent_id?: string | null
          parental_consent_at?: string | null
          phone?: string | null
          points?: number
          premium_until?: string | null
          school_grade?: string | null
          school_name?: string | null
          specialty_language?: string | null
          teacher_profile_completed?: boolean
          track?: string | null
          updated_at?: string
        }
        Update: {
          account_type?: string
          avatar_url?: string | null
          badges?: NonNullable<Json>
          basic_subscription_until?: string | null
          bio?: string | null
          cefr_level?: string | null
          created_at?: string
          email?: string | null
          full_name?: string | null
          has_basic_subscription?: boolean
          id?: string
          is_premium?: boolean
          kid_age?: number | null
          kid_name?: string | null
          learning_goal?: string | null
          level?: string | null
          parent_id?: string | null
          parental_consent_at?: string | null
          phone?: string | null
          points?: number
          premium_until?: string | null
          school_grade?: string | null
          school_name?: string | null
          specialty_language?: string | null
          teacher_profile_completed?: boolean
          track?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "profiles_parent_id_fkey"
            columns: ["parent_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      progress: {
        Row: {
          id: string
          language: string | null
          score: number
          skill: string
          student_id: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          id?: string
          language?: string | null
          score?: number
          skill: string
          student_id: string
          updated_at?: string
        }
        Update: {
          id?: string
          language?: string | null
          score?: number
          skill?: string
          student_id?: string
          updated_at?: string
        }
        Relationships: []
      }
      teacher_availability: {
        Row: {
          created_at: string
          end_time: string
          id: string
          start_time: string
          teacher_id: string
          updated_at: string
          weekday: number
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          end_time: string
          id?: string
          start_time: string
          teacher_id: string
          updated_at?: string
          weekday: number
        }
        Update: {
          created_at?: string
          end_time?: string
          id?: string
          start_time?: string
          teacher_id?: string
          updated_at?: string
          weekday?: number
        }
        Relationships: []
      }
      teacher_codes: {
        Row: {
          active: boolean
          code: string
          created_at: string
          created_by: string | null
          expires_at: string | null
          id: string
          max_uses: number
          revoked_at: string | null
          use_count: number
          used_at: string | null
          used_by: string | null
        }
        ComputedFields: never
        Insert: {
          active?: boolean
          code: string
          created_at?: string
          created_by?: string | null
          expires_at?: string | null
          id?: string
          max_uses?: number
          revoked_at?: string | null
          use_count?: number
          used_at?: string | null
          used_by?: string | null
        }
        Update: {
          active?: boolean
          code?: string
          created_at?: string
          created_by?: string | null
          expires_at?: string | null
          id?: string
          max_uses?: number
          revoked_at?: string | null
          use_count?: number
          used_at?: string | null
          used_by?: string | null
        }
        Relationships: []
      }
      teacher_widgets: {
        Row: {
          content: NonNullable<Json>
          created_at: string
          description: string | null
          id: string
          is_published: boolean
          language_id: string | null
          teacher_id: string
          title: string
          updated_at: string
          widget_type: string
        }
        ComputedFields: never
        Insert: {
          content?: NonNullable<Json>
          created_at?: string
          description?: string | null
          id?: string
          is_published?: boolean
          language_id?: string | null
          teacher_id: string
          title: string
          updated_at?: string
          widget_type: string
        }
        Update: {
          content?: NonNullable<Json>
          created_at?: string
          description?: string | null
          id?: string
          is_published?: boolean
          language_id?: string | null
          teacher_id?: string
          title?: string
          updated_at?: string
          widget_type?: string
        }
        Relationships: [
          {
            foreignKeyName: "teacher_widgets_language_id_fkey"
            columns: ["language_id"]
            isOneToOne: false
            referencedRelation: "languages"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_answer_keys: {
        Row: {
          exercise_id: string
          questions: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          exercise_id: string
          questions: NonNullable<Json>
        }
        Update: {
          exercise_id?: string
          questions?: NonNullable<Json>
        }
        Relationships: [
          {
            foreignKeyName: "unit_answer_keys_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: true
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_lesson_progress: {
        Row: {
          completed_at: string
          lesson_id: string
          student_id: string
        }
        ComputedFields: never
        Insert: {
          completed_at?: string
          lesson_id: string
          student_id: string
        }
        Update: {
          completed_at?: string
          lesson_id?: string
          student_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_lesson_progress_lesson_id_fkey"
            columns: ["lesson_id"]
            isOneToOne: false
            referencedRelation: "unit_lessons"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_lessons: {
        Row: {
          content: NonNullable<Json>
          id: string
          position: number
          title: string
          unit_id: string
        }
        ComputedFields: never
        Insert: {
          content?: NonNullable<Json>
          id?: string
          position: number
          title: string
          unit_id: string
        }
        Update: {
          content?: NonNullable<Json>
          id?: string
          position?: number
          title?: string
          unit_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_lessons_unit_id_fkey"
            columns: ["unit_id"]
            isOneToOne: false
            referencedRelation: "course_units"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_teacher_resources: {
        Row: {
          answer_key: string
          guide: string
          unit_id: string
        }
        ComputedFields: never
        Insert: {
          answer_key: string
          guide: string
          unit_id: string
        }
        Update: {
          answer_key?: string
          guide?: string
          unit_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_teacher_resources_unit_id_fkey"
            columns: ["unit_id"]
            isOneToOne: true
            referencedRelation: "course_units"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_writing: {
        Row: {
          body: string
          feedback: string
          lesson_id: string
          student_id: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          body?: string
          feedback?: string
          lesson_id: string
          student_id: string
          updated_at?: string
        }
        Update: {
          body?: string
          feedback?: string
          lesson_id?: string
          student_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_writing_lesson_id_fkey"
            columns: ["lesson_id"]
            isOneToOne: false
            referencedRelation: "unit_lessons"
            referencedColumns: ["id"]
          },
        ]
      }
      user_roles: {
        Row: {
          created_at: string
          id: string
          role: Database["public"]["Enums"]["app_role"]
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          role: Database["public"]["Enums"]["app_role"]
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          role?: Database["public"]["Enums"]["app_role"]
          user_id?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      activate_basic_subscription: {
        Args: {
          _amount: number
          _currency: string
          _days: number
          _provider: string
          _provider_ref: string
        }
        Returns: {
          invoice_id: string
          subscription_until: string
        }[]
      }
      activate_premium: {
        Args: {
          _amount: number
          _currency: string
          _days: number
          _plan: string
          _provider: string
          _provider_ref: string
        }
        Returns: {
          invoice_id: string
          premium_until: string
        }[]
      }
      admin_exists: { Args: Record<PropertyKey, never>; Returns: boolean }
      admin_grant_complimentary_access: {
        Args: {
          _days: number
          _plan: string
          _reason?: string
          _user_id: string
        }
        Returns: string
      }
      admin_link_existing_child: {
        Args: { _child_id: string; _parent_id: string }
        Returns: undefined
      }
      bootstrap_first_admin: {
        Args: Record<PropertyKey, never>
        Returns: undefined
      }
      can_student_access_exercise: {
        Args: { _exercise_id: string; _user_id: string }
        Returns: boolean
      }
      clone_template_to_exercise: {
        Args: { _template_id: string }
        Returns: string
      }
      complete_enrollment: {
        Args: { _enrollment_id: string }
        Returns: {
          completed_lessons: number
          course_id: string
          created_at: string
          id: string
          progress: number
          status: string
          updated_at: string
          user_id: string
        }
        SetofOptions: {
          from: "*"
          to: "enrollments"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      complete_teacher_profile: {
        Args: {
          _avatar: string
          _bio: string
          _full_name: string
          _specialty: string
        }
        Returns: undefined
      }
      complete_unit_lesson: { Args: { _lesson_id: string }; Returns: undefined }
      generate_teacher_code:
        | { Args: { _expires_at?: string }; Returns: string }
        | {
            Args: { _expires_at?: string; _max_uses?: number; _prefix?: string }
            Returns: string
          }
      has_role: {
        Args: {
          _role: Database["public"]["Enums"]["app_role"]
          _user_id: string
        }
        Returns: boolean
      }
      is_authorized_student: { Args: { _student_id: string }; Returns: boolean }
      is_exercise_assigned_to_user: {
        Args: { _exercise_id: string; _user_id: string }
        Returns: boolean
      }
      is_exercise_owner: {
        Args: { _exercise_id: string; _user_id: string }
        Returns: boolean
      }
      is_linked_parent: { Args: { _child_id: string }; Returns: boolean }
      mark_lesson_complete: {
        Args: { _enrollment_id: string; _lesson: number }
        Returns: {
          completed_lessons: number
          course_id: string
          created_at: string
          id: string
          progress: number
          status: string
          updated_at: string
          user_id: string
        }
        SetofOptions: {
          from: "*"
          to: "enrollments"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      redeem_teacher_code: { Args: { _code: string }; Returns: undefined }
      review_unit_writing: {
        Args: { _feedback: string; _lesson_id: string; _student_id: string }
        Returns: undefined
      }
      revoke_teacher_code: { Args: { _code: string }; Returns: undefined }
      save_unit_writing: {
        Args: { _body: string; _lesson_id: string }
        Returns: undefined
      }
      self_register_as_teacher: {
        Args: Record<PropertyKey, never>
        Returns: undefined
      }
      set_my_student_track:
        | {
            Args: { _account_type?: string; _track: string }
            Returns: {
              account_type: string
              avatar_url: string | null
              badges: NonNullable<Json>
              basic_subscription_until: string | null
              bio: string | null
              cefr_level: string | null
              created_at: string
              email: string | null
              full_name: string | null
              has_basic_subscription: boolean
              id: string
              is_premium: boolean
              kid_age: number | null
              kid_name: string | null
              learning_goal: string | null
              level: string | null
              parent_id: string | null
              parental_consent_at: string | null
              phone: string | null
              points: number
              premium_until: string | null
              school_grade: string | null
              school_name: string | null
              specialty_language: string | null
              teacher_profile_completed: boolean
              track: string | null
              updated_at: string
            }
            SetofOptions: {
              from: "*"
              to: "profiles"
              isOneToOne: true
              isSetofReturn: false
            }
          }
        | {
            Args: {
              _account_type?: string
              _age?: number
              _phone?: string
              _school_grade?: string
              _school_name?: string
              _track: string
            }
            Returns: {
              account_type: string
              avatar_url: string | null
              badges: NonNullable<Json>
              basic_subscription_until: string | null
              bio: string | null
              cefr_level: string | null
              created_at: string
              email: string | null
              full_name: string | null
              has_basic_subscription: boolean
              id: string
              is_premium: boolean
              kid_age: number | null
              kid_name: string | null
              learning_goal: string | null
              level: string | null
              parent_id: string | null
              parental_consent_at: string | null
              phone: string | null
              points: number
              premium_until: string | null
              school_grade: string | null
              school_name: string | null
              specialty_language: string | null
              teacher_profile_completed: boolean
              track: string | null
              updated_at: string
            }
            SetofOptions: {
              from: "*"
              to: "profiles"
              isOneToOne: true
              isSetofReturn: false
            }
          }
      submit_exercise:
        | {
            Args: { _answers: Json; _exercise_id: string }
            Returns: {
              max_score: number
              score: number
            }[]
          }
        | {
            Args: {
              _answers: Json
              _exercise_id: string
              _time_taken_seconds?: number
            }
            Returns: {
              max_score: number
              score: number
            }[]
          }
      submit_unit_exercise: {
        Args: { _answers: Json; _exercise_id: string }
        Returns: Json
      }
      unit_student_access: { Args: { _lesson_id: string }; Returns: boolean }
    }
    Enums: {
      app_role: "admin" | "teacher" | "student"
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {
      app_role: ["admin", "teacher", "student"],
    },
  },
} as const
