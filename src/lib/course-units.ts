import { queryOptions } from "@tanstack/react-query";
import { notFound } from "@tanstack/react-router";
import { supabase } from "@/integrations/supabase/client";
import type { Exercise } from "@/components/exercise-player";

export type UnitContent = { vocabulary?: string[]; examples?: string[]; expressions?: string[]; reading?: string; sections?: { heading: string; text: string }[]; speaking?: string[]; writing?: string; media_note?: string; listening_script?: string };
export type UnitFeedback = { score: number; max_score: number; attempt: number; feedback: { question: number; correct: boolean; explanation: string }[] };
export function courseUnitQuery(courseId: string, unitId: string) {
 return queryOptions({ queryKey: ["course-unit", courseId, unitId], staleTime: 0, queryFn: async () => {
  const { data: unit, error: ue } = await supabase.from("course_units").select("*").eq("id", unitId).eq("course_id",courseId).maybeSingle();
  if (ue) throw ue; if (!unit) throw notFound();
  const { data: lessons, error: le } = await supabase.from("unit_lessons").select("*").eq("unit_id",unitId).order("position");
  if (le) throw le;
  const ids = (lessons ?? []).map(l=>l.id);
  const { data: exercises, error: ee } = await supabase.from("exercises").select("id,title,type,content,unit_lesson_id,target_language,max_attempts").in("unit_lesson_id",ids).order("title");
  if (ee) throw ee;
  return {unit, lessons: (lessons ?? []).map(l=>({...l,content:l.content as UnitContent})), exercises: (exercises ?? []) as (Exercise & {unit_lesson_id:string; max_attempts:number})[]};
 }});
}
export function unitLearnerQuery(unitId: string) {
 return queryOptions({queryKey:["unit-learner",unitId],staleTime:0,queryFn:async()=>{
  const { data: auth, error: ae }=await supabase.auth.getUser(); if(ae || !auth.user) throw new Error("Please sign in.");
  const {data:ls,error:le}=await supabase.from("unit_lessons").select("id").eq("unit_id",unitId); if(le) throw le;
  const ids=(ls??[]).map(l=>l.id);
  const {data:ex,error:xe}=await supabase.from("exercises").select("id").in("unit_lesson_id",ids); if(xe) throw xe;
  const [p,s,w]=await Promise.all([
   supabase.from("unit_lesson_progress").select("lesson_id").eq("student_id",auth.user.id).in("lesson_id",ids),
   supabase.from("exercise_submissions").select("id,exercise_id,score,max_score,attempt_number,submitted_at").eq("student_id",auth.user.id).in("exercise_id",(ex??[]).map(e=>e.id)).order("submitted_at",{ascending:false}).limit(1500),
   supabase.from("unit_writing").select("lesson_id,body,feedback").eq("student_id",auth.user.id).in("lesson_id",ids)
  ]);
  if(p.error||s.error||w.error) throw p.error||s.error||w.error;
  return {completed:(p.data??[]).map(v=>v.lesson_id),submissions:s.data??[],writing:w.data??[]};
 }});
}
export function unitStaffQuery(unitId:string) {
 return queryOptions({queryKey:["unit-staff",unitId],queryFn:async()=>{
  const {data: resource,error:r}=await supabase.from("unit_teacher_resources").select("guide,answer_key").eq("unit_id",unitId).maybeSingle(); if(r) throw r;
  if(!resource) throw new Error("Teacher resources are unavailable.");
  const {data: ls,error:l}=await supabase.from("unit_lessons").select("id").eq("unit_id",unitId); if(l) throw l;
  const ids=(ls??[]).map(v=>v.id);
  const {data:writing,error:w}=await supabase.from("unit_writing").select("*").in("lesson_id",ids).order("updated_at",{ascending:false}).limit(100); if(w) throw w;
  const {data:ex,error:e}=await supabase.from("exercises").select("id").in("unit_lesson_id",ids); if(e) throw e;
  const {data:keys,error:k}=await supabase.from("unit_answer_keys").select("*").in("exercise_id",(ex??[]).map(v=>v.id)); if(k) throw k;
  return {resource,writing:writing??[],keys:keys??[]};
 }});
}
