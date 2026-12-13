{% macro affine(ds, more, branch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR11 LR10 ; INC LR10 1 ; INC LR8 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 {% if more %}; LD.MULT R0 LR10 {{ cr.in0 }}{% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.H {{ cr.qf_c1 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.H {{ cr.qf_c3 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR3 LR2 ;;
    INC LR3 128 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR5 {{ cr.plane_end }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR6 1 ;;
{% if in0_d2 <= 32 or in0_d2 % 32 == 0 %}
    {% set ds = cr.active ~ ('.L' if in0_d2 <= 32 else '.H') %}
    SET LR8 CR0 ;;
    BEQ LR9 LR5 final_row ;;
full_row:
    {{ affine(ds, true, 'BLT.S LR9 LR5 full_row') }}
final_row:
    {{ affine(ds, false) }}
{% elif in0_d2 > 32 and in0_d2 < 64 %}
{# Two rows per width group: no inner counter or setup on the hot path. #}
group:
    {{ affine(cr.active ~ '.H', true, 'BEQ LR9 LR5 final_row') }}
    {{ affine(cr.active ~ '.L', true, 'BEQ CR0 CR0 group') }}
final_row:
    {{ affine(cr.active ~ '.L', false) }}
{% else %}
group:
    SET LR8 CR0 ; BEQ LR7 CR0 tail_row ;;
full_row:
    {{ affine(cr.active ~ '.H', true, 'BLT.S LR8 LR7 full_row') }}
tail_row:
    BEQ LR9 LR5 final_row ;;
    {{ affine(cr.active ~ '.L', true, 'BEQ CR0 CR0 group') }}
final_row:
    {{ affine(cr.active ~ '.L', false) }}
{% endif %}
    BEQ LR6 {{ cr.in0_d1 }} wrap_channel ;;
    BLT.S LR10 {{ cr.total_rows }} channel ;;
    HALT ;;
wrap_channel:
    SET LR6 CR0 ; BLT.S LR10 {{ cr.total_rows }} channel ;;
    HALT ;;
