{% macro packedrow(slot) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 LR4 ; SET LR9 LR5 ;;
    SET LR10 LR4 ; SET LR11 LR5 ; INC LR1 1 ;;
    {% if slot * out0_d3 %}ADDBI LRD10 {{ slot * out0_d3 }} ;;{% endif %}
    {% for k in range((out0_d3 + 7) // 8) %}
      {% set off = [k * 8, out0_d3 - 8] | min %}
      {% if k == 0 and off %}ADDBI LRD8 {{ off }} ; ADDBI LRD10 {{ off }} ;;{% endif %}
      {% if k > 0 %}{% set prev = [(k - 1) * 8, out0_d3 - 8] | min %}ADDBI LRD8 {{ off - prev }} ; ADDBI LRD10 {{ off - prev }} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR7 ; INC LR7 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR7 ; INC LR7 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR7 ; INC LR7 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR7 ; INC LR7 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
{% macro group(n, label) %}
{% if out0_d3 == 32 %}
  {% for slot in range(n) %}
    {% if slot % 4 == 0 %}MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;; MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;{% endif %}
    {{ packedrow(slot % 4) }}
    {% if slot % 4 == 3 or slot == n - 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if slot % 4 == 3 %}{{ cr.ds_pair }}.H{% elif label == 'full' %}CR11.L{% else %}CR7.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;; INC LR2 1 ;;
    {% endif %}
  {% endfor %}
{% else %}
  {% for slot in range(n) %}
    {% for chunk in range((out0_d3 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;; INC LR1 1 ; INC LR2 1 ;;
    {% endfor %}
  {% endfor %}
{% endif %}
{% set used = (n * out0_d3 + 127) // 128 %}
{% set zeros = ((9 * out0_d3 + 1023) // 1024) * 8 - used %}
{% if zeros > 0 %}
{% if zeros <= 32 %}
    DEC LR2 1 ;;
    {% for z in range(zeros) %}
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endfor %}
    INC LR2 1 ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR11 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
zero_{{ label }}:
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR11 1 ; BLT.S LR11 {% if label == 'full' %}LR14{% else %}LR15{% endif %} zero_{{ label }} ;;
{% endif %}
{% endif %}
{% endmacro %}
plane:
{% if out0_d2 // 9 > 0 %}
    SET LR12 CR0 ;;
groups:
    {{ group(9, 'full') }}
    INC LR12 1 ; BLT.S LR12 LR13 groups ;;
{% endif %}
{% if out0_d2 % 9 %}{{ group(out0_d2 % 9, 'rem') }}{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planesm1 }} plane ;;
done:
    HALT ;;
