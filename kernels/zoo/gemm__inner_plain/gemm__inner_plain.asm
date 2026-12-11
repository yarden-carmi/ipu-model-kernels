{% set f = cr.full ~ '.L' %}
{% set chunks = (s0_k + 127) // 128 %}
{% set tiles = (out0_d1 + 127) // 128 %}
{% macro tile(label, count, ds) %}
    SET LR1 LR10 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR9 {{ cr.channels }} ; SET LR8 CR0 ;;
{% if count > 2 %}    INC LR8 {{ count - 2 }} ;;{% endif %}
{{ label }}_channel:
    LD.MULT R0 LR2 {{ cr.b }} ; SET LR6 LR3 ; SET LR7 LR11 ; SET LR15 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_b }}.L ; ACC.ADD.FIRST ; INC LR15 {{ chunks }} ;;
{{ label }}_chunk:
    LD.MULT R0 LR6 {{ cr.w }} ; SET LR12 CR0 ; SET LR4 LR7 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% if count > 1 %}
{{ label }}_row:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ f }} ; INC LR4 {{ chunks }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR5 LR12 ; INC LR12 1 ; BLT.S LR12 LR8 {{ label }}_row ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ f }} ; SET LR5 LR12 ; INC LR7 1 ; DEC LR15 1 ;;
    INC LR6 1 ; BNE LR15 CR0 {{ label }}_chunk ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.c }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_c }}.L ; ACC.ADD ; INC LR2 1 ; INC LR3 {{ chunks }} ; DEC LR9 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 {{ tiles }} ; BNE LR9 CR0 {{ label }}_channel ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
{% if tiles > 1 %}
    SET LR13 CR0 ;;
    INC LR13 {{ tiles - 1 }} ;;
full_tile:
    {{ tile('full', 128, f) }}
    INC LR10 1 ; DEC LR13 1 ;;
{% for i in range(chunks) %}
    INC LR11 128 ;;
{% endfor %}
    BNE LR13 CR0 full_tile ;;
{% endif %}
    {{ tile('tail', (out0_d1 - 1) % 128 + 1, cr.tail ~ '.L') }}
    HALT ;;
