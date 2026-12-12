{# The input view advances by height elements per output column. Walk its
   packed storage directly, adding the group padding only on group crossings. #}
{% set pad = (-16 * in0_d2) % 128 %}
{% macro gather() -%}
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L
{%- endmacro %}
{% macro step(carry=false) -%}
    ADD LR1 LR1 {{ cr.step_carry if carry else cr.step_rows }}.L ; INC.MODP2 LR2 LR15 7
{%- endmacro %}
{% macro chunk(n, limit, mask, label) %}
    SET LR4 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR4 1 {% if n > 1 and not pad and out0_d1 % 128 %}; B {{ label }}_start{% endif %} ;;
{% if n > 1 and not pad and out0_d1 % 128 %}
{{ label }}_carry:
    {{ step(true) }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ limit }} {{ label }}_start ;;
    B {{ label }}_last ;;
{% endif %}
{{ label }}_start:
{% if n > 1 %}
{% if pad %}
    {{ gather() }} ; INC LR4 1 ;;
    {{ advance_padded(label ~ '_step') }}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ limit }} {{ label }}_start ;;
{% elif out0_d1 % 128 %}
    {{ gather() }} ; INC LR4 1 ; BGE.S LR2 {{ cr.one }}.H {{ label }}_carry ;;
    {{ step() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ limit }} {{ label }}_start ;;
{% else %}
    {{ gather() }} ; INC LR4 1 ; ADD LR1 LR1 {{ cr.step_rows }}.L ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ limit }} {{ label }}_start ;;
{% endif %}
{% endif %}
{{ label }}_last:
    {{ gather() }} ; INC LR4 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
{% macro advance_padded(label) %}
    BGE.S LR2 {{ cr.one }}.H {{ label }}_carry ;;
    {{ step() }} ; B {{ label }}_group ;;
{{ label }}_carry:
    {{ step(true) }} ;;
{{ label }}_group:
{% if out0_d1 % (16 * in0_d2) %}
    ADD LR3 LR3 LR14 ;;
    BLT.S LR3 LR13 {{ label }}_done ;;
    SUB LR3 LR3 LR13 ; BGE.S LR2 {{ cr.step_carry }}.H {{ label }}_pad_carry ;;
    INC.MODP2 LR2 {{ cr.step_rows }}.H 7 ; B {{ label }}_done ;;
{{ label }}_pad_carry:
    INC.MODP2 LR2 {{ cr.step_rows }}.H 7 ; INC LR1 1 ;;
{{ label }}_done:
{% endif %}
{% endmacro %}

    DEC LR5 1 ;;
batch:
    SET LR6 LR9 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    ADD LR9 LR9 {{ cr.batch_rows }} ; SET LR10 CR0 ;;
row:
    SET LR1 LR6 ; SET LR2 LR7 ; SET LR3 LR8 ;;
{% set chunks = (out0_d2 + 127) // 128 %}
{% if chunks > 1 %}
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 {{ chunks - 1 }} ; INC LR12 {{ 126 if pad or out0_d1 % 128 else 125 }} ;;
full:
    {{ chunk(128, 'LR12', 'CR15.L', 'full_chunk') }}
{% if pad %}
    {{ advance_padded('full_advance') }}
{% elif out0_d1 % 128 %}
    BGE.S LR2 {{ cr.one }}.H full_carry ;;
    {{ step() }} ; B full_advanced ;;
full_carry:
    {{ step(true) }} ;;
full_advanced:
{% else %}
    ADD LR1 LR1 {{ cr.step_rows }}.L ;;
{% endif %}
    DEC LR11 1 ; BLT.S CR1 LR11 full ;;
{% endif %}
    {{ chunk((out0_d2 - 1) % 128 + 1, cr.tail ~ '.H', cr.tail ~ '.L', 'tail_chunk') }}
    INC LR10 1 ; INC.MODP2 LR7 CR1 7 ;;
    BGE.S LR10 {{ cr.out0_d1 }} batch_end ;;
{% if pad %}
    INC LR8 1 ;;
    BNE LR8 LR13 row_lane ;;
    SET LR8 CR0 ; SET LR7 CR0 ; INC LR6 1 ; B row ;;
row_lane:
{% endif %}
    BNE LR7 CR0 row ;;
    INC LR6 1 ; B row ;;
batch_end:
    BLT.S LR9 {{ cr.batch_end }} batch ;;
    HALT ;;
