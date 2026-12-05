{# One MULT per row, one word per row. Timing: MULT reads R0 at word start (so rows are loaded one word ahead), while
   LD.MULT and ACTIVATE read their LRs after the word's own increments, and BEQ/BLT read them at word start.
   Rows are visited chunk by chunk: a pass walks the groups at one chunk c, stride = chunks. Full chunks use the full
   lane ds half; the last chunk (c = chunks - 1) uses the partial ds half, which zeroes the lanes past d2. #}
{% macro mul(ds) %}MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.{{ ds }} {{ cr.qf_in0 }}.L{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4{% endmacro %}
    SET LR9 CR0 ;;
    BEQ LR9 {{ cr.cm1 }} lastpass ;;
fullpass:
    ADD LR1 LR9 CR0 ; SUB LR4 LR9 {{ cr.chunks }} ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 {{ cr.groups }} ;;
    BEQ LR7 CR1 ftail ;;
floop:
    {{ mul('H') }} ; ACC.ADD.FIRST ; {{ store('H') }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.chunks }} ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR6 1 ; BLT.S LR6 {{ cr.gm2 }} floop ;;
ftail:
    {{ mul('H') }} ; ACC.ADD.FIRST ; {{ store('H') }} ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR9 1 ; BLT.S LR9 {{ cr.cm2 }} fullpass ;;
lastpass:
    ADD LR1 LR9 CR0 ; SUB LR4 LR9 {{ cr.chunks }} ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 {{ cr.groups }} ;;
    BEQ LR7 CR1 ltail ;;
lloop:
    {{ mul('L') }} ; ACC.ADD.FIRST ; {{ store('L') }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.chunks }} ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR6 1 ; BLT.S LR6 {{ cr.gm2 }} lloop ;;
ltail:
    {{ mul('L') }} ; ACC.ADD.FIRST ; {{ store('L') }} ; ADD LR4 LR4 {{ cr.chunks }} ;;
    HALT ;;
