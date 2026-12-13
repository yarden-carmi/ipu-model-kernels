{# Each segment reads one source row and places its product lanes in an output row. #}
{% macro group(slots, tag) %}
{% set c = in0_d1 %}
{% set chunks = (c + 127) // 128 %}
{% set output_rows = (2 * c + 127) // 128 %}
{% for outrow in range(output_rows) %}
  {% for slot in range(slots) %}
    {% for chunk in range(chunks) %}
      {% set lo = [outrow * 128, slot * c + chunk * 128] | max %}
      {% set hi = [(outrow + 1) * 128, slot * c + [c, (chunk + 1) * 128] | min] | min %}
      {% if hi > lo %}
    SET LR2 LR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR2 {{ slot * chunks + chunk }} ; INC LR3 {{ chunk }} ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR12 {{ cr.index_lo }} ; SET LR13 {{ cr.index_hi }} ; SET LR14 {{ cr.index_lo }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR4 ;;
    SET LR15 {{ cr.index_hi }} ; SET LR7 CR0 ; SET LR8 CR0 ;;
    ADDBI LRD12 {{ lo - slot * c - chunk * 128 }} ; ADDBI LRD14 {{ lo - outrow * 128 }} ; INC LR8 {{ (hi - lo) // 8 }} ;;
{% if (hi - lo) // 8 %}
seg_{{ tag }}_{{ outrow }}_{{ slot }}_{{ chunk }}:
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 0 ;;
    ADDBI LRD12 8 ; ADDBI LRD14 8 ; INC LR7 1 ;;
    BLT.S LR7 LR8 seg_{{ tag }}_{{ outrow }}_{{ slot }}_{{ chunk }} ;;
{% endif %}
{% if (hi - lo) % 8 %}
    ADDBI LRD12 {{ - (8 - (hi - lo) % 8) }} ; ADDBI LRD14 {{ - (8 - (hi - lo) % 8) }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 {{ 8 - (hi - lo) % 8 }} ;;
{% endif %}
      {% endif %}
    {% endfor %}
  {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if outrow == output_rows - 1 %}{{ cr.tail }}.L{% else %}{{ cr.full }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ;;
rows:
    SET LR6 CR0 ;;
{% if out0_d3 // 2 > 0 %}
pair:
    {{ group(2, 'pair') }}
    ADD LR0 LR0 {{ cr.channel_rows }} ; INC LR6 1 ;;
    ADD LR0 LR0 {{ cr.channel_rows }} ;;
    BLT.S LR6 {{ cr.pairs }} pair ;;
{% endif %}
{% if out0_d3 % 2 %}
    {{ group(1, 'last') }}
    ADD LR0 LR0 {{ cr.channel_rows }} ;;
{% endif %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.row_groups }} rows ;;
    HALT ;;
