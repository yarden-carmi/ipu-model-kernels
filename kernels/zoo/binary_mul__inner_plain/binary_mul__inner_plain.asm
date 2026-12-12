{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro prod(c, a) %}
    MULT.VE LR14 {{ c }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ a }} ;;
{% endmacro %}
{% if in0_d3 % 128 == 0 and in0_d2 % 2 == 0 %}
{# With full rows and complete pairs, packing does not change physical row order. #}
{% macro stream_store(control) %}
    {{ prod(cr.fp_top, 'ADD.FIRST') }}
    MULT.VE LR14 {{ cr.fp_base }} 0 LR14 {{ full }} {{ qi }} ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; {{ control }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR14 {{ cr.in0 }} ;;
    DEC LR1 1 ;;
stream:
    {{ stream_store('LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR11 stream') }}
    {{ stream_store('INC LR1 1 ; HALT') }}
{% else %}
{# Move one contiguous part of an input row into the packed output row. #}
{% macro segment(src, dst, count, row, tag) %}
    SET LR4 LR1 ;;
    {% if row %} INC LR4 {{ row }} ; {% endif %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
    {% if src %} ADDBI LRD10 {{ src }} ; {% endif %}
    {% if dst %} ADDBI LRD12 {{ dst }} ; {% endif %} NOP ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ;;
    {% if count > 1 %}
    SET LR5 CR1 ;;
    {% if count > 2 %} INC LR5 {{ count - 2 }} ;; {% endif %}
seg_{{ tag }}:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADDBI LRD10 1 ; ADDBI LRD12 1 ; DEC LR5 1 ; BNE LR5 CR1 seg_{{ tag }} ;;
    {% endif %}
{% endmacro %}
{% macro group(slots, tag) %}
    {% for o in range((slots * in0_d3 + 127) // 128) %}
        {% for s in range(slots) %}
            {% for c in range((in0_d3 + 127) // 128) %}
                {% set start = [o * 128, s * in0_d3 + c * 128] | max %}
                {% set end = [(o + 1) * 128, s * in0_d3 + [in0_d3, (c + 1) * 128] | min] | min %}
                {% if end > start %}
                    {{ segment(start - s * in0_d3 - c * 128, start - o * 128, end - start, s * ((in0_d3 + 127) // 128) + c, tag ~ '_' ~ o ~ '_' ~ s ~ '_' ~ c) }}
                {% endif %}
            {% endfor %}
        {% endfor %}
        ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if o + 1 < (slots * in0_d3 + 127) // 128 %}{{ full }}{% elif slots == 2 %}{{ cr.ds_pair }}.L{% else %}{{ cr.htail }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
        INC LR3 1 ;;
    {% endfor %}
    {% if slots == 1 and (2 * in0_d3 + 127) // 128 > (in0_d3 + 127) // 128 %}
        {{ prod('CR0', 'ADD.FIRST') }}
        {{ prod('CR0', 'SUB') }}
        {% for p in range((2 * in0_d3 + 127) // 128 - (in0_d3 + 127) // 128) %}
        ACTIVATE.QUANTIZE identity {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
        INC LR3 1 ;;
        {% endfor %}
    {% endif %}
    INC LR1 {{ slots * ((in0_d3 + 127) // 128) }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 1 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 2 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 3 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 4 {{ cr.lut_exp2 }} LR14 ;;
    SET LR14 CR0 ;;
    {{ prod('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
{% if in0_d3 != 256 and in0_d3 != 49 %}
    BEQ {{ cr.qf_in0 }}.L LR8 scalar_ready ;;
{% endif %}
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    {{ prod(cr.fp_top, 'ADD.FIRST') }}
    {{ prod(cr.fp_base, 'SUB') }}
    {{ prod(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
scalar_ready:
    LD.MULT.CYCLIC LR14 {{ cr.out0 }} LR14 ;;
    SET LR1 CR0 ; SET LR8 LR7 ;;
channel:
{% if in0_d2 >= 2 %}
    SET LR9 LR6 ;;
pair:
    {{ group(2, 'pair') }}
    DEC LR9 1 ; BNE LR9 CR1 pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{ group(1, 'odd') }}
{% endif %}
    DEC LR8 1 ; BNE LR8 CR1 channel ;;
    HALT ;;
{% endif %}
