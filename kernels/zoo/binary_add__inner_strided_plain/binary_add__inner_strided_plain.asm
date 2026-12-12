{# Walk the strided in0 view in logical output order. Each scalar pair
   goes directly to its final accumulator lane, with independent QFs. #}
{% set blocks = (in0_d2 + 127) // 128 %}
{% set rem = (in0_d0 * in0_d1) % in0_d2 %}
{% set packed = ((in1_d1 + 63) // 64) * in1_d0 * 64 %}
{% set full = out0_d2 // 128 %}
{% set tail = out0_d2 % 128 %}
{% set fast = packed % 128 == 0 and in0_d2 >= 128 %}
{% set stride = in0_d0 * in0_d1 %}
{% set cycle = namespace(length=0) %}
{% for k in range(1, 17) %}
    {% if not cycle.length and (k * stride) % in0_d2 == 0 %}
        {% set cycle.length = k %}
    {% endif %}
{% endfor %}
{% set phased = fast and cycle.length and full == 1 and packed <= 1024 and cycle.length * stride // in0_d2 * blocks <= 255 %}

{# Interleave the destinations by the period of the in0 column walk.
   Within one phase, the source lane is fixed and both rows have fixed steps.
   LR2/LR3 are the starting column and row base for each successive phase;
   LR13 is restored to the next phase's starting row after each sweep. #}
{% macro step_source(n) %}
    {% set advance = n * stride %}
    {% set rows = (advance // in0_d2) * blocks %}
    {% for chunk in range(0, rows, 255) %}
        INC LR3 {{ [255, rows - chunk] | min }} ;;
    {% endfor %}
    {% if advance % in0_d2 %}
    INC LR2 {{ advance % in0_d2 }} ;;
    BLT.S LR2 {{ cr.source_depth }} wrap_{{ caller() | trim }} ;;
    SUB LR2 LR2 {{ cr.source_depth }} ; INC LR3 {{ blocks }} ;;
wrap_{{ caller() | trim }}:
    {% endif %}
{% endmacro %}
{% macro phased_row(tag, width, mask, next_block) %}
    {% set phases = [cycle.length, width] | min %}
    {% for phase in range(phases) %}
        {% set name = tag ~ '_' ~ phase %}
        {% set trips = (width - 1 - phase) // cycle.length %}
        SET LR4 CR0 ; SET LR11 CR0 {% if phase %}; INC LR13 {{ phase * packed // 128 }}{% if rem %} ; BLT.S LR2 {{ cr.source_depth }} {{ name }}_ready{% endif %}{% endif %} ;;
        {% if phase and rem %}
        SUB LR2 LR2 {{ cr.source_depth }} ; INC LR3 {{ blocks }} ;;
{{ name }}_ready:
        {% endif %}
        SET LR5 LR2 ; SET LR6 LR3 ; BLT.S LR2 {{ cr.row_limits }}.L {{ name }}_load ;;
        DEC LR5 128 ; INC LR6 1 ;;
{{ name }}_load:
        LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR4 {{ cycle.length - phase }} {% if trips and phase + (trips - 1) * cycle.length %}; INC LR11 {{ phase + (trips - 1) * cycle.length }}{% endif %} ;;
        {% if trips %}
{{ name }}_loop:
        MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR13 {{ cr.in1 }} ; INC LR4 {{ cycle.length }} ; BEQ LR4 LR11 {{ name }}_end ;;
        MULT.EE LR14 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; INC LR6 {{ cycle.length * stride // in0_d2 * blocks }} ; INC LR13 {{ cycle.length * packed // 128 }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; B {{ name }}_loop ;;
{{ name }}_end:
        {% else %}
        MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR13 {{ cr.in1 }} ; INC LR4 {{ cycle.length }} ;;
        {% endif %}
        {% if phase + 1 == phases %}
        MULT.EE LR14 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
        INC LR1 1 ;;
        {% else %}
        MULT.EE LR14 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; SET LR13 LR7 ; INC LR3 {{ stride // in0_d2 * blocks }} {% if rem %}; INC LR2 {{ rem }}{% endif %} ;;
        {% endif %}
        {% if phase + 1 == phases and next_block %}
            {% set n = width - phase %}
            {% set delta = (n - trips * cycle.length) * packed // 128 %}
            {% if delta > 0 %}INC LR13 {{ delta }} ;;{% endif %}
            {% if delta < 0 %}
                {% for chunk in range(0, -delta, 255) %}
                    DEC LR13 {{ [255, -delta - chunk] | min }} ;;
                {% endfor %}
            {% endif %}
            {% call step_source(n) %}{{ name }}{% endcall %}
        {% endif %}
    {% endfor %}
{% endmacro %}

{# LR2/LR3: in0 unpadded column and padded row base.
   LR13/LR14: in1 physical row and lane. LR7 is its depth-zero row. #}
{% macro gather(tag, end, mask) %}
{% if fast %}
    SUB LR4 LR0 CR1 ; B {{ tag }}_check ;;
{{ tag }}_pair:
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR13 {{ cr.in1 }} ; ADD LR3 LR3 {{ cr.source_stride }} {% if rem %}; INC LR2 {{ rem }}{% endif %} ; INC LR4 1 ; BEQ LR4 {{ end }} {{ tag }}_last ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR5 LR2 ; INC LR13 {{ packed // 128 }} ; BLT.S LR2 {{ cr.row_limits }}.L {{ tag }}_pair ;;
{{ tag }}_check:
{% if rem %}
    BLT.S LR2 {{ cr.source_depth }} {{ tag }}_locate ;;
    SUB LR2 LR2 {{ cr.source_depth }} ; INC LR3 {{ blocks }} ;;
{{ tag }}_locate:
{% endif %}
    SET LR5 LR2 ; SET LR6 LR3 ; BLT.S LR2 {{ cr.row_limits }}.L {{ tag }}_ready ;;
{{ tag }}_reduce:
    DEC LR5 128 ; INC LR6 1 ;;
    BGE.S LR5 {{ cr.row_limits }}.L {{ tag }}_reduce ;;
{{ tag }}_ready:
    LD.MULT R0 LR6 {{ cr.in0 }} ; B {{ tag }}_pair ;;
{{ tag }}_last:
    MULT.EE LR14 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; INC LR13 {{ packed // 128 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% else %}
    SUB LR4 LR0 CR1 ; B {{ tag }}_check ;;
{{ tag }}_wrap:
    SUB LR2 LR2 {{ cr.source_depth }} ; INC LR3 {{ blocks }} ;;
{{ tag }}_check:
{% if rem %}
    BGE.S LR2 {{ cr.source_depth }} {{ tag }}_wrap ;;
{% endif %}
    SET LR5 LR2 ; SET LR6 LR3 ; BLT.S LR2 {{ cr.row_limits }}.L {{ tag }}_load ;;
{{ tag }}_normalize:
    DEC LR5 128 ; INC LR6 1 ;;
    BGE.S LR5 {{ cr.row_limits }}.L {{ tag }}_normalize ;;
{{ tag }}_load:
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR13 {{ cr.in1 }} ; ADD LR3 LR3 {{ cr.source_stride }} {% if rem %}; INC LR2 {{ rem }}{% endif %} ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L {% if packed // 128 %}; INC LR13 {{ packed // 128 }}{% endif %} {% if packed % 128 %}; INC LR14 64{% endif %} ; BEQ LR4 {{ end }} {{ tag }}_store ;;
{% if packed % 128 %}
    BLT.S LR14 {{ cr.row_limits }}.L {{ tag }}_check ;;
    DEC LR14 128 ; INC LR13 1 ;;
{% endif %}
    B {{ tag }}_check ;;
{{ tag }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% if packed % 128 %}
    BLT.S LR14 {{ cr.row_limits }}.L {{ tag }}_stored ;;
    DEC LR14 128 ; INC LR13 1 ;;
{{ tag }}_stored:
{% endif %}
{% endif %}
{% endmacro %}

outer:
    SET LR8 LR15 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    SET LR7 CR0 ; SET LR14 LR15 ;;
    B pack_plane ;;
plane:
    SET LR2 LR8 ; SET LR3 LR9 ; SET LR13 LR7 ;;
{% if phased %}
    {{ phased_row('ph_full', 128, 'CR15.L', tail > 0) }}
    {% if tail %}
        {{ gather('tail', cr.tail ~ '.H', cr.tail ~ '.L') }}
    {% endif %}
{% else %}
{% if full %}
{% if full > 1 %}
    SET LR11 LR10 ;;
full_block:
{% endif %}
    {{ gather('full', cr.row_limits ~ '.H', 'CR15.L') }}
{% if full > 1 %}
    DEC LR11 1 ; BLT.S CR1 LR11 full_block ;;
{% endif %}
{% endif %}
{% if tail %}
    {{ gather('tail', cr.tail ~ '.H', cr.tail ~ '.L') }}
{% endif %}
{% endif %}
{% if packed % 128 and out0_d2 % 2 %}
    {# Undo the half-row parity change without changing the plane base. #}
    DEC LR14 64 ;;
    BGE.S LR14 LR0 parity_restored ;;
    INC LR14 128 ;;
parity_restored:
{% endif %}
    INC LR12 1 ;;
    BEQ LR12 {{ cr.source_width }} next_outer ;;
    INC LR8 {{ in0_d0 }} ; INC LR14 {{ in1_d0 }} ;;
pack_plane:
    BLT.S LR14 {{ cr.row_limits }}.L wrap_plane ;;
    DEC LR14 128 ; INC LR7 1 ; B pack_plane ;;
wrap_plane:
    BLT.S LR8 {{ cr.source_depth }} plane ;;
    SUB LR8 LR8 {{ cr.source_depth }} ; INC LR9 {{ blocks }} ; B wrap_plane ;;
next_outer:
    INC LR15 1 ;;
    BEQ LR15 {{ cr.outer_count }} done ;;
    B outer ;;
done:
    HALT ;;
