{# The in0 view uses flat addresses c * height + r within each batch.
   in1 instead has one physical row per feature, with batch on the lanes. #}
{% macro first(carry, last=false) %}
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R1 LR3 {{ cr.in1 }} ; INC LR4 1 {% if last %}; INC LR5 1{% endif %} {% if out0_d1 % 128 %}; BGE.S LR2 {{ cr.one }}.H {{carry}}{% endif %} ;;
{% endmacro %}
{% macro second() -%}
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.feature_step }} ; ADD LR1 LR1 LR14 ; INC.MODP2 LR2 {{ cr.height }} 7
{%- endmacro %}
{% macro chunk(n, limit, mask, label) %}
    SET LR4 CR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if out0_d1 % 128 %}; B {{label}}_start{% endif %} ;;
{% if out0_d1 % 128 %}
{% if n > 1 %}
{{label}}_carry:
    INC LR1 1 ; B {{label}}_prefetch ;;
{% endif %}
{{label}}_last_carry:
    INC LR1 1 ; B {{label}}_store ;;
{% endif %}
{{label}}_start:
{% if n > 1 %}
    {{ first(label ~ '_carry') }}
{{label}}_prefetch:
    {{ second() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{limit}} {{label}}_start ;;
{% endif %}
    {{ first(label ~ '_last_carry', true) }}
{{label}}_store:
    {{ second() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
    INC LR15 128 ; INC LR10 128 ; DEC LR5 1 ;;
batch:
    SET LR7 LR12 ; SET LR8 CR0 ; SET LR11 LR9 ;;
row:
    SET LR1 LR7 ; SET LR2 LR6 ; SET LR3 LR11 ;;
    INC LR13 {{ out0_d2 // 128 }} ;;
{% if out0_d2 // 128 %}
full_chunk:
    {{ chunk(128, cr.tail ~ '.H', 'CR15.L', 'full') }}
    DEC LR13 1 ; BGT.S LR13 CR1 full_chunk ;;
{% endif %}
{% if out0_d2 % 128 %}
    SET LR13 CR0 ;;
    INC LR13 {{ [0, out0_d2 % 128 - 2] | max }} ;;
    {{ chunk(out0_d2 % 128, 'LR13', cr.tail ~ '.L', 'tail') }}
    SET LR13 CR0 ;;
{% endif %}
    INC LR8 1 ; INC LR6 1 ; ADD LR11 LR11 {{ cr.input1_row_step }} ;;
    BLT.S LR6 LR15 row_end ;;
    SET LR6 CR0 ; INC LR7 1 ;;
row_end:
    BLT.S LR8 {{ cr.height }} row ;;
    SET LR6 CR0 ; ADD LR12 LR12 {{ cr.input_batch_rows }} ;;
    BGE.S LR12 {{ cr.input_batch_end }} done ; INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 same_group ;;
    INC LR9 1 ;;
same_group:
    ADD LR10 LR10 LR15 ; B batch ;;
done:
    HALT ;;
