static BOOL MTSBRequest(BOOL final){
 const char *ack=final?"com.memtrim.rewrite.sb.final.ack":"com.memtrim.rewrite.sb.ack";
 const char *request=final?"com.memtrim.rewrite.sb.final.request":"com.memtrim.rewrite.sb.request";
 int token=-1;if(notify_register_check(ack,&token)!=NOTIFY_STATUS_OK)return NO;
 uint64_t old=0,current=0;BOOL ok=notify_get_state(token,&old)==NOTIFY_STATUS_OK;
 if(ok)ok=notify_post(request)==NOTIFY_STATUS_OK;
 double end=MTNow()+10;
 while(ok&&MTNow()<end&&!MTCancelled){
  if(notify_get_state(token,&current)!=NOTIFY_STATUS_OK){ok=NO;break;}
  if(current!=old)break;usleep(10000);
 }
 notify_cancel(token);return ok&&!MTCancelled&&current!=old;
}
