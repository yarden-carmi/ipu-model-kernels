{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
    {# LR1 is kept one behind the row being stored (LR writes in a word run before its store).
       LR2 holds the row just loaded into R0 (before its INC in a loop word). #}
    SET LR2 CR0 ; SET LR1 CR0 ; SET LR0 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ LR1 {{ cr.last_row }} single ;;
    DEC LR1 1 ;;
{% if in0_d2 <= 128 %}
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
    B final ;;
single:
    DEC LR1 1 ;;
final:
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
group:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.chunksm2 }} group ;;
    BEQ LR4 {{ cr.othersm1 }} tail_last ;;
tail_word:
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ;;
next_group:
    INC LR4 1 ; SET LR5 CR0 ;;
    B group ;;
single:
    DEC LR1 1 ;;
tail_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% endif %}
