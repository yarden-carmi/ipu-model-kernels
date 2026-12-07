{% set width = out0_d2 %}
{% set chunks = (width + 127) // 128 %}
{% set period = 8 if width % 16 == 0 and width % 32 != 0 else 4 if width % 32 == 0 and width % 64 != 0 else 2 if width % 64 == 0 and width % 128 != 0 else 1 %}
{% macro segment(r, a, b) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT R1 LR5 {{ cr.in1 }} ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR6 {{ a % 128 }} ; INC LR7 {{ 128 + a % 128 }} ; INC LR8 {{ (r * width + a) % 128 }} ;;
    SET LR9 CR0 ;;
    INC LR9 {{ b - a }} ;;
segment_{{r}}_{{a}}:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.scalar }}.L ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.scalar }}.L ; DEC LR9 1 ;;
    INC LR8 1 ; INC LR6 1 ; INC LR7 1 ; BNE LR9 CR0 segment_{{r}}_{{a}} ;;
    {% if (r * width + b) % 128 == 0 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR4 LR10 ; SET LR12 CR0 ;;
group:
{% for r in range(period) %}
    {% for c in range(chunks) %}
        {% set start = c * 128 %}
        {% set end = [start + 128, width] | min %}
        {% set split = start + (128 - ((r * width + start) % 128)) %}
        {% if split < end %}
            {{ segment(r, start, split) }}
            {{ segment(r, split, end) }}
        {% else %}
            {{ segment(r, start, end) }}
        {% endif %}
        INC LR4 1 ; INC LR5 1 ;;
    {% endfor %}
    INC LR4 {{ (out0_d0 - 1) * chunks }} ;;
{% endfor %}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.groups }} group ;;
    INC LR10 {{ chunks }} ; INC LR11 1 ;;
    {% if out0_d1 % 64 %}
    MULT.EE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR13 CR0 ;;
padding:
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.padding_rows }} padding ;;
    {% endif %}
    BLT.S LR11 {{ cr.out0_d0 }} batch ;;
    HALT ;;
