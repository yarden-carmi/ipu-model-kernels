{% macro group(count) %}
{% if out0_d3 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
  {% for slot in range(count) %}
    {% for chunk in range(out0_d3 // 128) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 {% if slot != count - 1 or chunk != out0_d3 // 128 - 1 %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ; SET LR7 LR4 ; INC LR1 1 ; INC LR4 1 ;;
    {% endfor %}
  {% endfor %}
{% else %}
  SET LR12 CR0 ;;
  {% for slot in range(count) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR12 ; INC LR1 1 ;;
    INC LR12 1 ;;
  {% endfor %}
  {% for row in range((count * out0_d3 + 127) // 128) %}
    {% for slot in range(count) %}
      {% set begin = slot * out0_d3 %}
      {% set end = begin + out0_d3 %}
      {% set left = [begin, row * 128] | max %}
      {% set right = [end, (row + 1) * 128] | min %}
      {% if right > left %}
    SET LR12 CR0 ;;
    {% if slot %}INC LR12 {{ slot }} ;;{% endif %}
    LD.MULT R0 LR12 {{ cr.tmp }} ; SET LR8 {{ cr.index_lo }} ; SET LR9 {{ cr.index_hi }} ; SET LR10 {{ cr.index_lo }} ;;
    SET LR11 {{ cr.index_hi }} ;;
        {% for k in range((right-left+7)//8) %}
          {% set off = [k*8, right-left-8] | min %}
          {% if k == 0 %}
    ADDBI LRD8 {{ left-begin+off }} ; ADDBI LRD10 {{ left-row*128+off }} ;;
          {% else %}
          {% set prev = [(k-1)*8, right-left-8] | min %}
    ADDBI LRD8 {{ off-prev }} ; ADDBI LRD10 {{ off-prev }} ;;
          {% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
        {% endfor %}
      {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if row == (count * out0_d3 + 127) // 128 - 1 %}{{ cr.tails }}.{{ 'L' if count == 9 else 'H' }}{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR7 LR4 ; INC LR4 1 ;;
  {% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR6 CR0 ;;
{% if out0_d2 // 9 > 0 %}
full_group:
    {{ group(9) }}
    {% for z in range(((9 * out0_d3 + 1023) // 1024) * 8 - ((9 * out0_d3 + 127) // 128)) %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR7 LR4 ; INC LR4 1 ;;
    {% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.full_groups_last }} full_group ;;
{% endif %}
{% if out0_d2 % 9 %}
    {{ group(out0_d2 % 9) }}
    {% for z in range(((9 * out0_d3 + 1023) // 1024) * 8 - (((out0_d2 % 9) * out0_d3 + 127) // 128)) %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR7 LR4 ; INC LR4 1 ;;
    {% endfor %}
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.channels_last }} channel ;;
    HALT ;;
