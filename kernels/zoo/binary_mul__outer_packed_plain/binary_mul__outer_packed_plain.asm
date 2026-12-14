    {# binary_mul_col, handed layouts:
       in0 lanes=0 rows=[2,1] pack=P=min(64,128//B): row(s,chunk), lane=b+(c%P)*B
       in1 lanes=2 rows=[0,1]: row(b,c,tchunk)
       out0 lanes=3 rows=[0,1,2]: row(b,c,s,tchunk)
       out[b,c,s,t]=in0[b,c,s]*in1[b,c,t]. Loops b->c->s->t.
       R0 holds in0 row; scalar lane LR4 selects it in MULT.RC.VE.
       in1 streamed load-one-ahead into R_CYCLIC slot0 (LR0=0); load offsets read
       LR after the word's LR writes, so LR1 at a load word is row-1 before its INC.
       LR2 is out row-1 (store sees LR writes in its word).
       Tail word also loads t0 of the next s group (DEC LR1 Tc-1 then LD), so the
       snext path needs no prime word; c/b paths re-prime after fixing LR1.
       LR10=s_last LR11=c_last LR12=b_last LR13=Tc-2 LR14=P-1. #}
{% set B = in0_d0 %}
{% set C = in0_d1 %}
{% set S = in0_d2 %}
{% set T = in1_d2 %}
{% set P = 64 if 128 // B > 64 else 128 // B %}
{% set Cch = (C + P - 1) // P %}
{% set Tc = (T + 127) // 128 %}
{% set dsfull = cr.ds_pair ~ '.H' %}
{% set dstail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set tstart = 'tloop' if Tc > 1 else 'tail' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
{% if S > 1 %}    INC LR10 {{ S - 1 }} ;;
{% endif %}
{% if C > 1 %}    INC LR11 {{ C - 1 }} ;;
{% endif %}
{% if B > 1 %}    INC LR12 {{ B - 1 }} ;;
{% endif %}
{% if Tc > 2 %}    INC LR13 {{ Tc - 2 }} ;;
{% endif %}
{% if P > 1 %}    INC LR14 {{ P - 1 }} ;;
{% endif %}
    DEC LR2 1 ; DEC LR1 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B gprime ;;
gprime:
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; INC LR1 1 ; SET LR5 CR0 ; B {{ tstart }} ;;
{% if Tc > 1 %}
tloop:
    MULT.RC.VE LR0 LR4 0 LR0 {{ dsfull }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ dsfull }} {{ qo }} {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; INC LR2 1 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 LR13 tloop ;;
{% endif %}
tail:
    MULT.RC.VE LR0 LR4 0 LR0 {{ dstail }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ dstail }} {{ qo }} {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR6 1{% if Tc > 1 %} ; DEC LR1 {{ Tc - 1 }} ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0{% endif %}{% if S > 1 %} ; BLT.S LR6 LR10 snext{% endif %} ;;
    SET LR6 CR0 ; INC LR7 1{% if Tc > 1 %} ; INC LR1 {{ Tc - 1 }}{% endif %} ; BEQ LR7 LR11 bcheck ;;
cnext:
{% set dneg = (S - 1) * Cch %}
    {% if dneg > 0 %}DEC LR3 {{ dneg }} ; {% endif %}INC LR1 1 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; BEQ LR9 LR14 cwrap ;;
    INC LR4 {{ B }} ; INC LR9 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B {{ tstart }} ;;
cwrap:
    INC LR3 1 ; SET LR4 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B {{ tstart }} ;;
bcheck:
    BEQ LR8 LR12 done ;;
bnext:
    SET LR7 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
{% set dback = (S - 1) * Cch + (C - 1) // P %}
    INC LR8 1{% if dback > 0 %} ; DEC LR3 {{ dback }}{% endif %} ; INC LR1 1 ;;
    SET LR5 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; B {{ tstart }} ;;
done:
    HALT ;;
{% if S > 1 %}
snext:
    INC LR3 {{ Cch }} ; SET LR5 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B {{ tstart if Tc > 1 else 'gprime' }} ;;
{% endif %}
