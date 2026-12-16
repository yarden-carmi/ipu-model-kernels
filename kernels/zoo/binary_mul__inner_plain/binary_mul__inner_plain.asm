{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(c, acc) %}
    MULT.VE LR14 {{ c }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro group(valid) %}
  {% if in0_d3 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% for slot in range(9) %}
      {% for chunk in range(in0_d3 // 128) %}
        {% if slot < valid %}
    {% if in0_d3 == 256 %}
    MULT.VE LR14 {{ cr.scale_eighth }} 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 {% if slot * (in0_d3 // 128) + chunk + 1 < valid * (in0_d3 // 128) %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
    {% else %}
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 {% if slot * (in0_d3 // 128) + chunk + 1 < valid * (in0_d3 // 128) %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
    {% endif %}
        {% else %}
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
        {% endif %}
      {% endfor %}
    {% endfor %}
    {% for p in range(((-9 * in0_d3) % 1024) // 128) %}
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endfor %}
  {% else %}
    {% for row in range((9 * in0_d3 + 127) // 128) %}
    {{ product('CR0', 'ADD.FIRST') }}
      {% for slot in range(valid) %}
        {% set start = [row * 128, slot * in0_d3] | max %}
        {% set end = [(row + 1) * 128, (slot + 1) * in0_d3] | min %}
        {% if end > start %}
    SET LR3 LR1 ;;
    INC LR3 {{ slot * ((in0_d3 + 127) // 128) + (start - slot * in0_d3) // 128 }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
          {% for b in range((end - start + 7) // 8) %}
            {% set n = [8, end - start - b * 8] | min %}
            {% set src = ((start - slot * in0_d3 + b * 8) % 128 - (8 - n)) % 256 %}
            {% set dst = (start - row * 128 + b * 8 - (8 - n)) % 256 %}
    SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxlo }} ; SET LR6 {{ cr.idxlo }} ;;
    SET LR7 {{ cr.idxlo }} ; ADDBI LRD4 4 ;;
    ADDBI LRD6 4 ;;
    SET LR4 {{ cr.idxlo }} ; SET LR6 {{ cr.idxlo }} ;;
    ADDBI LRD4 {{ src }} ; ADDBI LRD6 {{ dst }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD4 LRD6 {{ 8 - n }} ;;
          {% endfor %}
        {% endif %}
      {% endfor %}
    {% if row * 128 >= valid * in0_d3 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% elif (row + 1) * 128 > valid * in0_d3 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.output_ds }}.{{ 'L' if valid == 9 else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endif %}
    {% endfor %}
    {% for p in range(((-9 * in0_d3) % 1024) // 128) %}
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endfor %}
    INC LR1 {{ valid * ((in0_d3 + 127) // 128) }} ;;
  {% endif %}
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% if in0_d3 >= 80 %}
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.scale_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_neg, 'SUB') }}
    {{ product(cr.scale_nx, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ;;
channel:
    SET LR9 CR0 ;;
    {% if in0_d2 // 9 %}
groups:
    {{ group(9) }}
    INC LR9 1 ; BLT.S LR9 LR10 groups ;;
    {% endif %}
    {% if in0_d2 % 9 %}
    {{ group(in0_d2 % 9) }}
    {% endif %}
    INC LR11 1 ; BLT.S LR11 LR12 channel ;;
    HALT ;;
