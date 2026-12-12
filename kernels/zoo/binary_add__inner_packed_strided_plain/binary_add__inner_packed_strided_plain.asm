{# Walk the strided input view as (row, lane) in the packed input planes.
   In output row order, adjacent (item, batch) slots are adjacent input
   elements; only a channel transition needs the strided address step. #}
{% set plane = in0_d1 * in0_d2 %}
{% set aligned = plane % 128 == 0 %}
{% set pack = [1, 128 // out0_d0] | max %}
{% set full = pack * out0_d0 %}
{% set tail = (out0_d1 % pack) * out0_d0 %}
{% set stride = out0_d0 * out0_d1 %}
{% if aligned and full == 128 and not tail %}
{# Every output row is a contiguous input0 row; channel boundaries
   do not interrupt the stream. Alternate the two input loads. #}
{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR3 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR14 stream{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 * (out0_d1 // pack) > 1 %}
stream:
    {# Store and branch both use the current output row. #}
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
    HALT ;;
{% else %}
{% macro advance(id, q, z, column=false) %}
{% if column %}
    ADD {{ q }} {{ q }} {{ cr.column_q }} ; ADD {{ z }} {{ z }} {{ cr.column_z }} ; INC LR5 1 ;;
{% else %}
    INC {{ z }} 1 ;;
{% endif %}
{% if not column or stride % (128 if aligned else plane) %}
    BLT.S {{ z }} {{ cr.span }} {{ id }}_ready ;;
    SUB {{ z }} {{ z }} {{ cr.span }} ; ADD {{ q }} {{ q }} {{ cr.wrap_rows }} ;;
{{ id }}_ready:
{% endif %}
{% endmacro %}

{% macro gather_row(id, active, mask) %}
{% if aligned and stride % 128 == 0 and active == 128 and full % 128 == 0 %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR3 1 ;;
{% else %}
    SET LR2 CR0 ; SET LR12 CR0 ;;
{% if active > 1 %}
    INC LR12 {{ active - 1 }} ;;
{% endif %}
{{ id }}_element:
{% if aligned %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% else %}
    SET LR11 LR3 ; SET LR8 LR4 ;;
{{ id }}_address:
    BLT.S LR8 LR10 {{ id }}_load ;;
    DEC LR8 128 ; INC LR11 1 ; B {{ id }}_address ;;
{{ id }}_load:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% endif %}
    MULT.EE {{ 'LR4' if aligned else 'LR8' }} CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ;;
    {{ advance(id, 'LR3', 'LR4') }}
    INC LR2 1 ; BLT.S LR2 LR12 {{ id }}_element ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    INC LR10 128 ;;
channel:
    SET LR3 LR6 ; SET LR4 LR7 ; SET LR13 CR0 ;;
{% if out0_d1 // pack %}
group:
{% for r in range(full // 128) %}
    {{ gather_row('full_' ~ r, 128, cr.one ~ '.H') }}
{% endfor %}
{% if full % 128 %}
    {{ gather_row('group_tail', full % 128, cr.tail ~ '.L') }}
{% endif %}
    INC LR13 1 ; BLT.S LR13 {{ cr.groups }} group ;;
{% endif %}
{% if tail %}
    {{ gather_row('channel_tail', tail, cr.tail ~ '.H') }}
{% endif %}
    BGE.S LR5 {{ cr.last_column }} done ;;
    {{ advance('channel', 'LR6', 'LR7', true) }}
    B channel ;;
done:
    HALT ;;
{% endif %}
