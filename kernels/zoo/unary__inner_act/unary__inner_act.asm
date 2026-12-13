{# Reuse each broadcast denominator tile across all numerator rows.
   Take reciprocal(gain * denominator) and restore the gain after the
   product. Restoring it in the reciprocal row instead can overflow
   before the numerator is applied. #}
{% set chunks = (out0_d2 + 127) // 128 %}
{% macro product(ds, prefetch=false, label='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR5 {{ cr.bound }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.clamp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.clamp }} LR6 ;;
    MULT.RC.VE LR6 {{ cr.gain }} 0 LR0 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR5 {{ cr.bound }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR3 {{ chunks }} ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3{% if prefetch %} ; INC LR4 {{ chunks }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR4 {{ lr.row_branch_limit }} {{ label }}{% endif %} ;;
{% endmacro %}
{% macro tile(ds, label) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR4 LR2 ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.inverse }} LR0 ; SET LR3 LR2 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.inverse }} LR0 ;;
    DEC LR3 {{ chunks }} ;;
{% if out0_d1 > 1 %}
{{ label }}:
    {{ product(ds, true, label) }}
{% endif %}
    {{ product(ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    INC LR5 128 ; INC LR6 128 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1{% if i > 0 %} ; INC LR1 1{% endif %} ;;
{% endfor %}
    {# Build a positive scalar from |reciprocal(0)|. R1 keeps it live
       across every numerator row for the ACC.MAX bounds. #}
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.limit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.limit }} ;;
    MULT.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.limit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.limit }} ;;
{% if chunks > 32 %}
tiles:
    {{ tile(cr.full, 'full_rows') }}
    INC LR2 1 ; BLT.S LR2 {{ lr.tile_branch_limit }} tiles ;;
{% else %}
{% for i in range(chunks - 1) %}
    {{ tile(cr.full, 'full_rows_' ~ i) }}
    INC LR2 1 ;;
{% endfor %}
{% endif %}
    {{ tile(cr.tail, 'tail_rows') }}
    HALT ;;
