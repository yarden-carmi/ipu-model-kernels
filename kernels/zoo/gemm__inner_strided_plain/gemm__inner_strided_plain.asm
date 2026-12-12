{# Channel tiles in lanes; feature rows stream through one cyclic slot. #}
{% macro mac() %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
{%- endmacro %}
{% macro weight() %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% set aligned = s0_k % in0_d3 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 {{ cr.s0_m }} ; SET LR10 CR0 ;;
sample:
    SET LR4 CR0 ; SET LR5 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR3 LR2 ; SET LR6 LR10 ; {{ weight() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ weight() }} ; SET LR7 {{ cr.row_count if aligned else cr.s0_k }}{% if aligned %} ; SET LR6 CR0{% endif %} ;;
{% if aligned %}
feature_row:
{% for group in range((in0_d3 + 31) // 32) %}
{% for i in range(32) %}
{% if 32 * group + i < in0_d3 - 1 %}
    {{ mac() }} ; {{ weight() }}{% if group or i %} ; INC LR6 1{% endif %}{% if not group and not i %} ; DEC LR7 1{% endif %} ;;
{% endif %}
{% endfor %}
{% endfor %}
{% if in0_d3 == 1 %}
    DEC LR7 1 ;;
{% endif %}
    {% if in0_d3 > 1 %}INC LR6 1 ; {% endif %}BEQ LR7 CR0 final_feature ;;
    {{ mac() }} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ weight() }} ; SET LR6 CR0 ; B feature_row ;;
{% else %}
feature:
    DEC LR7 1 ;;
    BEQ LR7 CR0 final_feature ;;
    {{ mac() }} ; {{ weight() }} ;;
    INC LR6 1 ;;
    BLT.S LR6 LR15 feature ;;
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR6 CR0 ; B feature ;;
{% endif %}
final_feature:
    {{ mac() }} ; LD.MULT R0 LR1 {{ cr.in1 }} ; DEC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR5 CR0 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; DEC LR9 1 ;;
    INC LR1 1 ; BEQ LR9 CR0 done ;;
{% if aligned %}
    ADD LR2 LR2 {{ cr.row_count }} ; B sample ;;
{% else %}
    SET LR2 LR3 ; SET LR10 LR6 ;;
    INC LR10 1 ;;
    BLT.S LR10 LR15 sample ;;
    INC LR2 1 ; SET LR10 CR0 ; B sample ;;
{% endif %}
done:
    HALT ;;
