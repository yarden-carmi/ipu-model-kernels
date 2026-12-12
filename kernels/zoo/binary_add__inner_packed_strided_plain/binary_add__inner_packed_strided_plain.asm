{# The strided view's dense address is (column * d1 + item) * d0 + batch.
   Walk it in that order, inserting padding only in the output row stream. #}
{% set aligned = in0_d1 * in0_d2 % 128 == 0 %}
{% set tail = (out0_d1 % 256) * out0_d0 %}
{% macro literal(reg, n) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ n % 255 }} ;;
{% for i in range(n // 255) %}
    INC {{ reg }} 255 ;;
{% endfor %}
{% endmacro %}

{% macro add_row(mask, next=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR11 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if next %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.fast_limit }} fast{% endif %} ;;
{% endmacro %}

{% macro gather_row(id, active, mask, repeat) %}
{% if repeat %}{{ id }}_row:{% endif %}
{% if aligned and tail % 128 == 0 %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR3 1 ;;
{% else %}
    SET LR2 CR0 ; SET LR12 CR0 ;;
    DEC LR2 1 ; INC LR12 {{ active - 1 }} ;;
{{ id }}_element:
{% if aligned %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% else %}
    SET LR11 LR3 ; SET LR8 LR4 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
{{ id }}_address:
    BLT.S LR8 LR10 {{ id }}_load ;;
    DEC LR8 128 ; INC LR11 1 ; B {{ id }}_address ;;
{{ id }}_load:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% endif %}
    MULT.EE {{ 'LR9' if aligned else 'LR8' }} CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 {% if aligned %}; SET LR9 LR4{% endif %}; INC LR4 1 ;;
    BLT.S LR4 {{ cr.span }} {{ id }}_ready ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{ cr.wrap_rows }} ;;
{{ id }}_ready:
{% if active > 1 %}
    BLT.S LR2 LR12 {{ id }}_element ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; SET LR11 LR1 ; INC LR1 1 {% if repeat %}; DEC LR13 1 ; BLT.S CR1 LR13 {{ id }}_row{% endif %} ;;
{% endmacro %}

{% macro rows(id, elements) %}
{% if aligned and tail % 128 == 0 and 0 < elements // 128 <= 32 %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% for i in range(elements // 128) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR11 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if not loop.last %}; LD.MULT R0 LR3 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
{% if elements // 128 %}
    {{ literal('LR13', elements // 128) }}
    {{ gather_row(id ~ '_full', 128, cr.one ~ '.H', true) }}
{% endif %}
{% if elements % 128 %}
    {{ gather_row(id ~ '_tail', elements % 128, cr.tail ~ '.L', false) }}
{% endif %}
{% endif %}
{% endmacro %}

{% if aligned and not tail %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast:
    {{ add_row(cr.one ~ '.H', true) }}
    {{ add_row(cr.one ~ '.H') }}
    HALT ;;
{% else %}
column:
{% if out0_d1 >= 256 %}
    {{ literal('LR14', out0_d1 // 256) }}
group:
    {{ rows('group', 256 * out0_d0) }}
    DEC LR14 1 ; BLT.S CR1 LR14 group ;;
{% endif %}
{% if tail %}
    {{ rows('last', tail) }}
{% set padding = 2 * out0_d0 - (tail + 127) // 128 %}
{% if padding %}
{% macro zero_row(repeat=false) %}
    SET LR11 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if repeat %}; DEC LR13 1 ; BLT.S CR1 LR13 padding_row{% endif %} ;;
{% endmacro %}
{% if padding <= 32 %}
{% for i in range(padding) %}
    {{ zero_row() }}
{% endfor %}
{% else %}
    {{ literal('LR13', padding) }}
padding_row:
    {{ zero_row(true) }}
{% endif %}
{% endif %}
{% endif %}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.out0_d2 }} column ;;
    HALT ;;
{% endif %}
