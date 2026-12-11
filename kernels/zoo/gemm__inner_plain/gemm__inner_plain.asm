{% set f = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; BNE LR2 {{ cr.tiles }} tile ;;
{% endmacro %}
    SET LR9 CR0 ; SET LR3 CR0 ; DEC LR1 1 ;;
row:
    SET LR2 CR0 ; SET LR5 LR1 ; ADD LR12 LR9 {{ cr.pitch }} ;;
tile:
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR11 LR9 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ rq }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
chunk:
    SET LR8 LR1 ; INC LR11 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
{% if s0_k % 128 %}
    SET LR7 {{ cr.slot }} ;;
    BNE LR11 LR12 tap ;;
    SET LR7 CR0 ;;
{% if s0_k % 128 == 1 %}
    B drain ;;
{% else %}
{% if s0_k % 128 == 2 %}
    DEC LR7 1 ;;
{% elif s0_k % 128 > 3 %}
    INC LR7 {{ s0_k % 128 - 3 }} ;;
{% endif %}
{% endif %}
{% endif %}
tap:
    MULT.RC.VE LR0 LR8 0 LR0 {{ f }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; BLT.S LR8 {{ 'LR7' if s0_k % 128 else cr.slot }} tap ;;
drain:
    MULT.RC.VE LR0 LR8 0 LR0 {{ f }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; BEQ LR11 LR12 finish ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; B chunk ;;
finish:
    INC LR2 1 ;;
{% if s0_n % 128 %}
    BEQ LR2 {{ cr.tiles }} tail ;;
    {{ store(f) }}
tail:
    {{ store(cr.tail ~ '.L') }}
{% else %}
    {{ store(f) }}
{% endif %}
    SET LR9 LR12 ; BLT.S LR3 {{ cr.output_rows }} row ;;
    HALT ;;
