import { createFileRoute, Link, useRouter, type ErrorComponentProps } from "@tanstack/react-router";
import { useSuspenseQuery } from "@tanstack/react-query";
import { authorizeWorkspace } from "@/lib/workspace-guard";
import { courseUnitQuery, unitLearnerQuery } from "@/lib/course-units";
import { UnitLesson } from "@/components/unit-lesson";
import { AppShell } from "@/components/app-shell";
import { pageHead } from "@/lib/page-head";
export const Route=createFileRoute("/_authenticated/courses/$id_/units/$unit")({
 validateSearch:(s:Record<string,unknown>):{lesson?:number}=>({lesson:typeof s['lesson']==="number"?s['lesson']:1}),
 beforeLoad:()=>authorizeWorkspace(["student"]),
 loader:async({context,params})=>{await context.queryClient.ensureQueryData(courseUnitQuery(params.id,params.unit));await context.queryClient.ensureQueryData(unitLearnerQuery(params.unit));},
 head:()=>pageHead("Let's Eat! — Unit 1","Five English A1 lessons about food, lunch, want and need."),
 pendingComponent:()=> <p className="p-10">Loading your unit…</p>,
 errorComponent:({error,reset}:ErrorComponentProps)=>{const router=useRouter();return <div className="p-10"><p>{error instanceof Error?error.message:"The unit could not load."}</p><button onClick={()=>{router.invalidate();reset()}}>Try again</button></div>},
 notFoundComponent:()=> <p className="p-10">Unit not found.</p>, component:UnitPage
});
function UnitPage(){
 const {id,unit}=Route.useParams();const {lesson:n}=Route.useSearch();
 const {data}=useSuspenseQuery(courseUnitQuery(id,unit));const {data:learner}=useSuspenseQuery(unitLearnerQuery(unit));
 const lesson=data.lessons.find(l=>l.position===n)??data.lessons[0];
 const scores=Object.fromEntries(learner.submissions.slice().reverse().map(s=>[s.exercise_id,s]));
 const quizzes=data.exercises.filter(e=>e.title.startsWith("Unit 1 quiz"));const quizTaken=quizzes.every(e=>!!scores[e.id]);
 const qScore=quizzes.reduce((a,e)=>a+(scores[e.id]?.score??0),0);const qMax=quizzes.reduce((a,e)=>a+(scores[e.id]?.max_score??0),0);
 return <AppShell><main className="max-w-6xl mx-auto p-4 sm:p-8 space-y-6" dir="ltr"><Link to="/courses/$id" params={{id}} className="text-primary">← Back to course</Link>
 <header className="rounded-3xl border bg-primary/10 p-6 sm:p-8"><p className="text-primary font-bold">English A1 · Supplementary Unit {data.unit.number}</p><h1 className="text-4xl font-bold my-3">{data.unit.title}</h1><p>{data.unit.description}</p><p className="text-sm mt-4 text-muted-foreground">Your original course lessons and progress stay unchanged.</p></header>
 {!lesson?<section className="rounded-xl border p-6"><p>Enroll in English A1 — Beginning to access these lessons.</p><Link className="text-primary" to="/courses/$id" params={{id}}>Open the course enrollment page</Link></section>:<>
 <div className="rounded-2xl border bg-card p-5"><p className="font-bold mb-3">Unit progress: {learner.completed.length}/5 lessons</p><div className="h-3 bg-muted rounded-full overflow-hidden" role="progressbar" aria-label="Unit completion" aria-valuemin={0} aria-valuemax={5} aria-valuenow={learner.completed.length}><div className="h-full bg-primary rounded-full" style={{width:`${learner.completed.length/5*100}%`}}/></div>{quizTaken&&<p className="mt-3 font-semibold">Unit quiz — latest saved result: {qScore}/{qMax}</p>}{learner.completed.length===5&&<p className="text-lg font-bold mt-3">Well done! You completed Let's Eat!</p>}</div>
 <div className="grid lg:grid-cols-[250px_minmax(0,1fr)] gap-6"><nav aria-label="Unit lessons" className="space-y-3">{data.lessons.map(l=><Link key={l.id} to="/courses/$id/units/$unit" params={{id,unit}} search={{lesson:l.position}} className={`block rounded-xl border p-4 font-semibold ${l.id===lesson.id?"bg-primary text-primary-foreground":"bg-card"}`}>{l.position}. {l.title} {learner.completed.includes(l.id)?"✓":""}</Link>)}</nav>
 <UnitLesson key={lesson.id} lesson={lesson} unitId={unit} exercises={data.exercises.filter(e=>e.unit_lesson_id===lesson.id)} scores={scores} writing={learner.writing.find(w=>w.lesson_id===lesson.id)} completed={learner.completed.includes(lesson.id)} canComplete={data.lessons.filter(l=>l.position<lesson.position).every(l=>learner.completed.includes(l.id))}/></div>
 </>}
 </main></AppShell>
}
