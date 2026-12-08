{% set ip = (128 // in0_d3) if in0_d3 <= 128 and in0_d2 % (128 // in0_d3) == 0 else 1 %}
{% set op = (128 // out0_d3) if out0_d3 <= 128 and out0_d2 % (128 // out0_d3) == 0 else 1 %}
{% set hybrid = ip == 1 and in0_d3 <= 128 %}
{% if hybrid %}
{# Reduce four vector taps before gathering the even lanes. When the
   output packs multiple rows, keep one reduced window per packed item. #}
{% macro vector_max(slot, first=false) -%}
MULT.RC.VE {{ slot }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro gather(offset) %}
    SET LR8 {{ cr.src_lo }} ; SET LR9 {{ cr.src_hi }} ; LD.MULT R0 LR3 {{ cr.window }} ; INC LR3 1 ;;
    SET LR10 {{ cr.dst_lo }} ; SET LR11 {{ cr.dst_hi }} ;;
    {% if offset %}ADDBI LRD10 {{ offset }} ;;{% endif %}
    {% for group in range(out0_d3 // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 {% if not loop.first %}; ADDBI LRD8 16 ; ADDBI LRD10 8{% endif %} ;;
    {% endfor %}
    {% if out0_d3 % 8 %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 {{ 16 * (out0_d3 // 8) - 2 }} ; INC LR13 {{ offset + 8 * (out0_d3 // 8) - 1 }} ;;
    {% for lane in range(out0_d3 % 8) %}
    MULT.EE LR12 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR13 {{ cr.one }}.L ; INC LR12 2 ; INC LR13 1 ;;
    {% endfor %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR1 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR5 128 ; INC LR6 129 ; DEC LR1 1 ;;
row:
    SET LR3 CR0 ;;
{% for j in range(op) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    {{ vector_max('LR0', true) }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR5 ; INC LR1 1 ;;
    {{ vector_max('LR4') }} ;;
    {{ vector_max('LR5') }} ;;
    {{ vector_max('LR6') }} ; ACTIVATE.QUANTIZE identity {{ cr.window_ds }}.L {{ cr.qf_in0 }}.L {{ cr.window }} LR3 ;;
    INC LR3 1 ;;
{% endfor %}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for j in range(op) %}
    {{ gather(j * out0_d3) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
{% else %}
{% macro scan(first, tag, offset, dest) %}
    SET LR3 CR0 ; SET LR4 CR0 ;;
    {% if dest %}INC LR3 {{ dest }} ;;{% endif %}
    DEC LR3 1 ;;
    {% if offset %}INC LR4 {{ offset }} ;;{% endif %}
    DEC LR4 1 ;;
scan_{{ tag }}:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR3 {{ cr.one }}.L ; INC LR4 1 ; INC LR3 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 1 ; BLT.S LR3 LR5 scan_{{ tag }} ;;
{% endmacro %}
{% macro load_row() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ;;
    {% if ip == 1 and in0_d3 > 128 %}LD.MULT R1 LR1 {{ cr.in0 }} ;; INC LR1 1 ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
{% for j in range(op) %}
    SET LR5 CR0 ;;
    INC LR5 {{ (j + 1) * out0_d3 - 1 }} ;;
    {{ load_row() }}
    {{ scan(true, 'top' ~ j, 0, j * out0_d3) }}
    {% if ip == 1 %}
    {{ load_row() }}
    {% endif %}
    {{ scan(false, 'bottom' ~ j, in0_d3 if ip > 1 else 0, j * out0_d3) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
{% endif %}
