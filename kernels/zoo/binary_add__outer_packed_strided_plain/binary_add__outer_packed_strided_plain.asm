{# In each batch the view reads flat offset y + z * out0_d1.
   Track its quotient q and remainder r by in0_d2, together with
   the row base of the packed pair containing r. #}
{% macro literal(reg, n) %}
    SET {{ reg }} CR0 ;;
{% if n >= 256 %}
    INC {{ reg }} {{ n // 256 }} ;;
{% for bit in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if n % 256 %}
    INC {{ reg }} {{ n % 256 }} ;;
{% endif %}
{% endmacro %}
{% macro advance(id, q, r, pair, step) %}
{% set n = step % in0_d2 %}
{% if step // in0_d2 > 255 %}
    {{ literal('LR0', step // in0_d2) }}
    ADD {{ q }} {{ q }} LR0 ;;
{% elif step // in0_d2 %}
    INC {{ q }} {{ step // in0_d2 }} ;;
{% endif %}
{% if n %}
{% if n > 255 %}
    {{ literal('LR0', n) }}
    ADD {{ r }} {{ r }} LR0 {% if n // 2 %}; ADD {{ pair }} {{ pair }} {{ cr.column_pairs }}{% endif %} ;;
{% else %}
    INC {{ r }} {{ n }} {% if n // 2 %}; ADD {{ pair }} {{ pair }} {{ cr.column_pairs }}{% endif %} ;;
{% endif %}
{% if n % 2 %}
    SET LR7 {{ r }} ;;
    INC.MODP2 LR7 CR0 1 ;;
    BNE LR7 CR0 {{ id }}_carry_done ;;
    ADD {{ pair }} {{ pair }} {{ cr.group_rows }} ;;
{{ id }}_carry_done:
{% endif %}
    BLT.S {{ r }} {{ cr.in0_d2 }} {{ id }}_ready ;;
    SUB {{ r }} {{ r }} {{ cr.in0_d2 }} ; INC {{ q }} 1 ; SUB {{ pair }} {{ pair }} {{ cr.wrap_pairs }} ;;
{% if in0_d2 % 2 %}
    SET LR7 {{ r }} ;;
    INC.MODP2 LR7 CR0 1 ;;
    BEQ LR7 CR0 {{ id }}_ready ;;
    SUB {{ pair }} {{ pair }} {{ cr.group_rows }} ;;
{% endif %}
{{ id }}_ready:
{% else %}
    NOP ;;
{% endif %}
{% endmacro %}

{% macro add_row(id, active, mask) %}
    SET LR2 CR0 ;;
{{ id }}_gather:
    SET LR6 LR5 ; SET LR7 LR4 ;;
    INC.MODP2 LR7 CR0 1 ;;
    BEQ LR7 CR0 {{ id }}_even ;;
    ADD LR7 LR3 {{ cr.in0_d1 }} ; B {{ id }}_address ;;
{{ id }}_even:
    SET LR7 LR3 ;;
{{ id }}_address:
{% for bit in range(8, -1, -1) %}
{% set stride = 128 * (2 ** bit) %}
{% if stride < 2 * in0_d1 %}
    {{ literal('LR0', stride) }}
    BLT.S LR7 LR0 {{ id }}_skip_{{ bit }} ;;
    SUB LR7 LR7 LR0 {% if bit < 8 %}; INC LR6 {{ 2 ** bit }}{% else %}; INC LR6 128 ; INC LR6 128{% endif %} ;;
{{ id }}_skip_{{ bit }}:
{% endif %}
{% endfor %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR0 CR0 ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.full_one }}.H ; BLT.S LR2 LR14 {{ id }}_next ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR6 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B {{ id }}_stored ;;
{{ id }}_next:
    {{ advance(id, 'LR3', 'LR4', 'LR5', out0_d1) }}
    INC LR2 1 ; B {{ id }}_gather ;;
{{ id }}_stored:
{% endmacro %}

    {{ literal('LR13', out0_d0 - 1) }}
batch:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 LR15 ;;
    {{ literal('LR11', out0_d1 - 1) }}
row:
    SET LR3 LR8 ; SET LR4 LR9 ; SET LR5 LR10 ;;
{% if out0_d2 >= 128 %}
    SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR12 {{ out0_d2 // 128 - 1 }} ;;
    INC LR14 127 ;;
full:
    {{ add_row('full', 128, cr.full_one ~ '.L') }}
    DEC LR12 1 ; BEQ LR12 CR0 full_done ;;
    {{ advance('block', 'LR3', 'LR4', 'LR5', out0_d1) }}
    B full ;;
full_done:
{% endif %}
{% if out0_d2 % 128 %}
{% if out0_d2 >= 128 %}
    {{ advance('tail_step', 'LR3', 'LR4', 'LR5', out0_d1) }}
{% endif %}
    {{ literal('LR14', out0_d2 % 128 - 1) }}
    {{ add_row('tail', out0_d2 % 128, cr.tail ~ '.L') }}
{% endif %}
    DEC LR11 1 ; BEQ LR11 CR0 batch_done ;;
    {{ advance('row_step', 'LR8', 'LR9', 'LR10', 1) }}
    B row ;;
batch_done:
    ADD LR15 LR15 {{ cr.batch_rows }} ; DEC LR13 1 ; BNE LR13 CR0 batch ;;
    HALT ;;
