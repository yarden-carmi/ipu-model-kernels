{% set chunks = (out0_d1 + 127) // 128 %}
{# Clamp in both directions before the final NX8 store: an all-infinite
   product row would otherwise choose its scale without any finite values. #}
{% macro product(ds, next_row=false, branch='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST{% if next_row %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    MULT.EE LR7 {{ cr.bound }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.clamp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.clamp }} LR8 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR7 {{ cr.bound }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{{ branch }} ;;
{% endmacro %}
{% macro row(last) %}
{% if chunks > 32 %}
    SET LR4 CR0 ;;
inner_{{ 'last' if last else 'loop' }}:
    {{ product(cr.full, true, ' ; INC LR4 1 ; BLT.S LR4 LR14 inner_' ~ ('last' if last else 'loop')) }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full, true) }}
{% endfor %}
{% endif %}
    {{ product(cr.tail, not last, '' if last else ' ; INC LR3 1 ; BLT.S LR3 LR15 rows') }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.LUT 0 {{ cr.lut_reciprocal }} LR0 ; SET LR5 CR0 ; DEC LR2 1 ; SET LR9 CR1 ;;
{% for i in range(1, 5) %}
    INC LR5 1 ; LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR5{% if i == 1 %} ; SET LR7 CR0 ; SET LR8 CR0{% elif i == 2 %} ; INC LR7 128 ; INC LR8 128{% elif i == 3 %} ; SET LR3 CR0{% endif %} ;;
{% endfor %}
    {# Scale away from reciprocal's subnormal epsilon, then undo the gain once. #}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.EE LR0 {{ cr.gain }} 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.clamp }} LR9 ; LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT R1 LR9 {{ cr.clamp }} ;;
{% if out0_d0 > 1 %}
rows:
    {{ row(false) }}
{% endif %}
    {{ row(true) }}
    HALT ;;
