{# Keep the original in0 view walk: within each batch, (r,c) lives at
   flat address c * height + r. in1 packs sixteen consecutive items. #}
{% macro first(carry) %}
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 {% if out0_d2 % 128 %}; LD.MULT R1 LR9 {{ cr.in1 }}{% endif %} {% if out0_d1 % 128 %}; BGE.S LR2 {{ cr.one }}.H {{carry}}{% endif %} ;;
{% endmacro %}
{% macro advance() -%}
    ADD LR1 LR1 LR14 ; INC.MODP2 LR2 {{ cr.height }} 7
{%- endmacro %}
{% macro second() -%}
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L
{%- endmacro %}
{% macro chunk(n, limit, mask, label) %}
    SET LR4 CR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if out0_d1 % 128 %}; B {{label}}_start{% endif %} ;;
{% if out0_d1 % 128 %}
{% if n > 1 %}
{{label}}_carry:
{% if out0_d2 % 128 %}
    INC LR1 1 ; B {{label}}_prefetch ;;
{% else %}
    {# Select the larger row step directly, so the carry and next load share a word. #}
    ADD LR1 LR1 {{ cr.height_rows_carry }} ; INC.MODP2 LR2 {{ cr.height }} 7 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{limit}} {{label}}_start ;;
    B {{label}}_last ;;
{% endif %}
{% endif %}
{{label}}_last_carry:
    INC LR1 1 ; B {{label}}_finish ;;
{% endif %}
{{label}}_start:
{% if n > 1 %}
{% if out0_d2 % 128 == 0 and out0_d1 % 128 == 0 %}
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR1 LR1 LR14 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{limit}} {{label}}_start ;;
{% else %}
    {{ first(label ~ '_carry') }}
{{label}}_prefetch:
{% if out0_d2 % 128 %}
    {{ second() }} ; {{ advance() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 {{label}}_next ;;
    INC LR9 1 ;;
{{label}}_next:
    BLT.S LR4 {{limit}} {{label}}_start ;;
{% else %}
    {{ advance() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{limit}} {{label}}_start ;;
{% endif %}
{% endif %}
{% endif %}
{{label}}_last:
    {{ first(label ~ '_last_carry') }}
{{label}}_finish:
{% if out0_d2 % 128 %}
    {{ second() }} ; {{ advance() }} ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 {{label}}_done ;;
    INC LR9 1 ;;
{{label}}_done:
{% else %}
    {# With an aligned feature width, pack-16 adds padding only at the batch end. #}
    {{ advance() }} ; LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR9 1 ;;
{% endif %}
{% endmacro %}
    DEC LR5 1 ;;
batch:
    SET LR7 LR12 ; SET LR8 CR0 ; SET LR9 LR11 ;;
    ADD LR11 LR11 {{ cr.input1_batch_rows }} ; SET LR10 CR0 ; SET LR15 CR0 ;;
row:
    SET LR1 LR7 ; SET LR2 LR6 ; INC LR13 {{ out0_d2 // 128 }} ;;
{% if out0_d2 // 128 %}
full_chunk:
    {{ chunk(128, cr.tail ~ '.H', 'CR15.L', 'full') }}
    DEC LR13 1 ; BGT.S LR13 CR1 full_chunk ;;
{% endif %}
{% if out0_d2 % 128 %}
    INC LR13 {{ [0, out0_d2 % 128 - 2] | max }} ;;
    {{ chunk(out0_d2 % 128, 'LR13', cr.tail ~ '.L', 'tail') }}
    SET LR13 CR0 ;;
    INC.MODP2 LR15 CR1 4 ;;
    BNE LR15 CR0 row_end_input1 ;;
    BEQ LR10 CR0 row_end_input1 ;;
    SET LR10 CR0 ; INC LR9 1 ;;
row_end_input1:
{% endif %}
    INC LR8 1 ; INC.MODP2 LR6 CR1 7 ;;
    BNE LR6 CR0 row_end ;;
    INC LR7 1 ;;
row_end:
    BLT.S LR8 {{ cr.height }} row ;;
    SET LR6 CR0 ; ADD LR12 LR12 {{ cr.input_batch_rows }} ;;
    BLT.S LR12 {{ cr.input_batch_end }} batch ;;
    HALT ;;
