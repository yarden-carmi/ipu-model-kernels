{# Follow the strided view in storage order coordinates (q,z). An aligned
   input plane uses (physical row,lane); otherwise q is the padded plane
   base row and z the dense offset within that plane. #}
{% set plane = in0_d1 * in0_d2 %}
{% set aligned = plane % 128 == 0 %}
{% set span = 128 if aligned else plane %}
{% set stride = out0_d0 * out0_d1 %}
{% macro literal(reg, n) %}
    SET {{ reg }} CR0 ;;
{% if n < 256 %}
{% if n %}
    INC {{ reg }} {{ n }} ;;
{% endif %}
{% else %}
{% for bit in range(16, -1, -1) %}
{% if n >= 2 ** bit %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (n // (2 ** bit)) % 2 %}
    INC {{ reg }} 1 ;;
{% endif %}
{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}

{% macro advance(id, q, z, column=false, amount=1) %}
{% if column %}
    ADD {{ q }} {{ q }} {{ cr.column_q }} ; ADD {{ z }} {{ z }} {{ cr.column_z }} ;;
{% else %}
    {% if amount == 1 %}INC {{ z }} 1{% else %}ADD {{ z }} {{ z }} {{ cr.out0_d0 }}{% endif %} ;;
{% endif %}
{% if not column or stride % span %}
{{ id }}_wrap:
    BLT.S {{ z }} {{ cr.span }} {{ id }}_ready ;;
    SUB {{ z }} {{ z }} {{ cr.span }} ; ADD {{ q }} {{ q }} {{ cr.wrap_rows }} {% if not column and amount > span %}; B {{ id }}_wrap {% endif %};;
{{ id }}_ready:
{% endif %}
{% endmacro %}

{% macro gather_row(id, active, mask, branch) %}
{{ id }}_row:
{% if aligned and out0_d2 % 128 == 0 and active == 128 %}
    SET LR2 CR0 ; SET LR12 CR0 ; SET LR11 LR4 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR2 1 ; INC LR12 126 ;;
{{ id }}_element:
    MULT.EE LR11 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR3 LR3 {{ cr.column_q }} {% if stride % 128 %}; ADD LR4 LR4 {{ cr.column_z }} ; BLT.S LR4 LR8 {{ id }}_prefetch{% endif %} ;;
{% if stride % 128 %}
    DEC LR4 128 ; INC LR3 1 ;;
{{ id }}_prefetch:
{% endif %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR11 LR4 ; BLT.S LR2 LR12 {{ id }}_element ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR5 128 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BGE.S LR5 {{ cr.last_column }} {{ id }}_next_item ;;
    {{ advance(id ~ '_column', 'LR3', 'LR4', true) }}
    B {{ id }}_next_row ;;
{{ id }}_next_item:
    {{ advance(id ~ '_item', 'LR6', 'LR7', amount=out0_d0) }}
    SET LR3 LR6 ; SET LR4 LR7 ; SET LR5 CR0 ;;
{{ id }}_next_row:
    INC LR1 1 ; DEC LR13 1 ; BLT.S CR1 LR13 {{ id }}_row ;;
{% else %}
    SET LR2 CR0 ; SET LR12 CR0 ;;
    DEC LR2 1 {% if active > 1 %}; INC LR12 {{ active - 1 }}{% endif %} ;;
{{ id }}_element:
{% if aligned %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% else %}
    SET LR11 LR3 ; SET LR8 LR4 ; INC LR0 128 ;;
{{ id }}_address:
    BLT.S LR8 LR0 {{ id }}_load ;;
    DEC LR8 128 ; INC LR11 1 ; B {{ id }}_address ;;
{{ id }}_load:
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR0 CR0 ;;
{% endif %}
    MULT.EE {{ 'LR4' if aligned else 'LR8' }} CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR5 1 ; BEQ LR5 {{ cr.last_column }} {{ id }}_next_item ;;
    {{ advance(id ~ '_column', 'LR3', 'LR4', true) }}
    B {{ id }}_next_lane ;;
{{ id }}_next_item:
    {{ advance(id ~ '_item', 'LR6', 'LR7', amount=out0_d0) }}
    SET LR3 LR6 ; SET LR4 LR7 ; SET LR5 CR0 ;;
{{ id }}_next_lane:
    BLT.S LR2 LR12 {{ id }}_element ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR11 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if branch %}; DEC LR13 1 ; BLT.S CR1 LR13 {{ id }}_row{% endif %} ; INC LR1 1 ;;
{% endif %}
{% endmacro %}

{% macro rows(id, elements) %}
{% if elements // 128 %}
    {{ literal('LR13', elements // 128) }}
    {{ gather_row(id ~ '_full', 128, cr.one ~ '.H', true) }}
{% endif %}
{% if elements % 128 %}
    {{ gather_row(id ~ '_tail', elements % 128, cr.tail ~ '.L', false) }}
{% endif %}
{% endmacro %}

batch:
    SET LR6 LR9 ; SET LR7 LR10 ; SET LR3 LR9 ;;
    SET LR4 LR10 ; SET LR5 CR0 ;;
{% if out0_d1 >= 256 %}
    {{ literal('LR14', out0_d1 // 256) }}
group:
    {{ rows('group', 256 * out0_d2) }}
    DEC LR14 1 ; BLT.S CR1 LR14 group ;;
{% endif %}
{% if out0_d1 % 256 %}
    {{ rows('last', (out0_d1 % 256) * out0_d2) }}
{% if 2 * out0_d2 > ((out0_d1 % 256) * out0_d2 + 127) // 128 %}
    {{ literal('LR13', 2 * out0_d2 - ((out0_d1 % 256) * out0_d2 + 127) // 128) }}
padding_row:
    SET LR11 LR1 ; INC LR1 1 ; DEC LR13 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; BLT.S CR1 LR13 padding_row ;;
{% endif %}
{% endif %}
    INC LR15 1 ;;
    BGE.S LR15 {{ cr.out0_d0 }} done ;;
    {{ advance('batch', 'LR9', 'LR10') }}
    B batch ;;
done:
    HALT ;;
