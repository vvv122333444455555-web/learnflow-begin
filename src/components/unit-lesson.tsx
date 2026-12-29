import { useState } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { ExercisePlayer, type Exercise } from "@/components/exercise-player";
import { supabase } from "@/integrations/supabase/client";
import { speak, isSpeechSupported } from "@/hooks/use-speech";
import type { UnitContent, UnitFeedback } from "@/lib/course-units";
import { toast } from "sonner";

export function UnitLesson({ lesson, exercises, unitId, staff=false, scores={}, writing, completed, canComplete=true }: {
 lesson: {id:string;position:number;title:string;content:UnitContent}; exercises:(Exercise & {max_attempts:number})[]; unitId:string;staff?:boolean;
 scores?:Record<string,{score:number;max_score:number;attempt_number:number}>; writing?:{body:string;feedback:string};completed?:boolean;canComplete?:boolean;
}) {
 const qc=useQueryClient(); const [body,setBody]=useState(writing?.body??"");
 const refresh=()=>qc.invalidateQueries({queryKey:["unit-learner",unitId]});
 const save=useMutation({mutationFn:async()=>{const {error}=await supabase.rpc("save_unit_writing",{_lesson_id:lesson.id,_body:body});if(error)throw error;},onSuccess:()=>{refresh();toast.success("Writing saved for teacher review.");},onError:()=>toast.error("Writing could not be saved. Please try again.")});
 const finish=useMutation({mutationFn:async()=>{const {error}=await supabase.rpc("complete_unit_lesson",{_lesson_id:lesson.id});if(error)throw error;},onSuccess:()=>{refresh();toast.success("Well done! Lesson completed.");},onError:(e)=>toast.error(e instanceof Error?e.message:"Submit each activity and finish previous lessons first.")});
 const c=lesson.content;
 return <article className="space-y-6" dir="ltr">
  <div className="rounded-3xl border bg-primary/5 p-6"><p className="text-sm font-semibold text-primary">Lesson {lesson.position} · English A1</p><h2 className="text-3xl font-bold mt-2">{lesson.title}</h2></div>
  {!!c.vocabulary?.length&&<section className="rounded-2xl border bg-card p-6"><h3 className="text-xl font-bold mb-4">New words</h3><div className="flex flex-wrap gap-3">{c.vocabulary.map(w=><div key={w} className="rounded-xl border bg-muted p-3 text-lg font-semibold">{w}<Audio text={w}/></div>)}</div></section>}
  {!!c.expressions?.length&&<Block title="Lunch expressions" text={c.expressions.join("\n")}/>}
  {!!c.examples?.length&&<Block title="Examples" text={c.examples.join("\n")}/>}
  {c.reading&&<Block title="Read about Mia" text={c.reading}/>}
  {c.sections?.map(s=><Block key={s.heading} title={s.heading} text={s.text}/>)}
  {c.media_note&&<p className="text-sm text-muted-foreground border rounded-xl p-4">{c.media_note}</p>}
  {!!c.speaking?.length&&<section className="rounded-2xl border bg-card p-6"><h3 className="font-bold text-xl">Speak with a partner</h3><p className="text-sm text-muted-foreground my-2">Practice only — speaking and pronunciation are not automatically assessed.</p><ul className="list-disc pl-5 space-y-2">{c.speaking.map(s=><li key={s}>{s}<Audio text={s}/></li>)}</ul></section>}
  {c.writing&&<section className="rounded-2xl border bg-card p-6 space-y-3"><h3 className="font-bold text-xl">Write in English</h3><p>{c.writing}</p><p className="text-sm text-muted-foreground">Teacher-reviewed practice; not included in your automatic quiz score.</p>{!staff&&<><label className="block font-semibold" htmlFor="unit-writing">Your writing</label><textarea id="unit-writing" value={body} onChange={e=>setBody(e.target.value)} maxLength={5000} rows={6} className="w-full rounded-xl border bg-background p-3"/><button className="rounded-xl bg-primary text-primary-foreground px-5 py-3 disabled:opacity-50" disabled={save.isPending||!body.trim()} onClick={()=>save.mutate()}>{save.isPending?"Saving…":"Save writing"}</button>{writing?.feedback&&<p className="rounded-xl bg-muted p-4">Teacher feedback: {writing.feedback}</p>}</>}</section>}
  {exercises.map(e=><UnitActivity key={e.id} exercise={e} unitId={unitId} staff={staff} score={scores[e.id]}/>)}
  {!staff&&<section className="rounded-2xl border bg-card p-6"><p className="text-sm text-muted-foreground mb-3">Submit all activities before completing this lesson. Finish lessons in order. Retries are welcome; no minimum score is required.</p><button disabled={completed||!canComplete||finish.isPending} onClick={()=>finish.mutate()} className="rounded-xl bg-primary text-primary-foreground px-6 py-3 font-bold disabled:opacity-50">{completed?"✓ Lesson completed":finish.isPending?"Saving…":"Complete lesson"}</button></section>}
 </article>;
}
function Audio({text}:{text:string}){return <button type="button" aria-label={`Listen: ${text}`} disabled={!isSpeechSupported()} onClick={()=>speak(text,"en-US")} className="ml-2 rounded-full border px-2 py-1 text-sm disabled:opacity-50">♫</button>}
function Block({title,text}:{title:string;text:string}){return <section className="rounded-2xl border bg-card p-6"><h3 className="text-xl font-bold mb-3">{title}<Audio text={text}/></h3><p className="whitespace-pre-line leading-relaxed">{text}</p></section>}
function UnitActivity({exercise,unitId,staff,score}:{exercise:Exercise & {max_attempts:number};unitId:string;staff:boolean;score?:{score:number;max_score:number;attempt_number:number}}){
 const qc=useQueryClient();const [result,setResult]=useState<UnitFeedback|null>(null);const [retry,setRetry]=useState(0);
 const submit=useMutation({mutationFn:async(answers:Record<string,unknown>)=>{const {data,error}=await supabase.rpc("submit_unit_exercise",{_exercise_id:exercise.id,_answers:answers as import("@/integrations/supabase/types").Json});if(error)throw error;return data as unknown as UnitFeedback;},onSuccess:r=>{setResult(r);qc.invalidateQueries({queryKey:["unit-learner",unitId]});},onError:()=>toast.error("Answers could not be saved. Check your enrollment and remaining attempts, then try again.")});
 return <section className="rounded-2xl border bg-card p-5 space-y-4"><h3 className="text-xl font-bold">{exercise.title}</h3>{score&&<p className="text-sm text-muted-foreground">Latest saved score: {score.score}/{score.max_score} · Attempt {score.attempt_number}</p>}
 {staff?<p className="text-sm text-muted-foreground">{exercise.type} · Review questions below. Learner submissions are separate from this preview.</p>:null}
 {result?<div aria-live="polite" className="space-y-3"><h4 className="text-xl font-bold">{result.score===result.max_score?"Excellent!":"Keep learning!"} {result.score}/{result.max_score}</h4>{result.feedback.map(f=><p key={f.question} className="rounded-xl bg-muted p-3">{f.correct?"✓":"Try again"} · Question {f.question+1}: {f.explanation}</p>)}<button disabled={result.attempt>=exercise.max_attempts} onClick={()=>{setResult(null);setRetry(retry+1)}} className="rounded-xl border px-5 py-3 font-semibold">Try again</button></div>:
 <fieldset disabled={staff||submit.isPending||(score?.attempt_number??0)>=exercise.max_attempts} className="min-w-0 disabled:opacity-60"><ExercisePlayer key={retry} ex={exercise} language="en" onSubmit={a=>submit.mutate(a)} /></fieldset>}
 {submit.isPending&&<p role="status">Saving answers…</p>}
 </section>;
}
