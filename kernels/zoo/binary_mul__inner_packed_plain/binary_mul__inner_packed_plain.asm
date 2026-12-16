{% macro packedrow(slot) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 LR4 ; SET LR9 LR5 ;;
    SET LR10 LR4 ; SET LR11 LR5 ; INC LR1 1 ;;
    {% if slot * out0_d3 %}ADDBI LRD10 {{ slot * out0_d3 }} ;;{% endif %}
    {% for k in range((out0_d3 + 7) // 8) %}
      {% set off = [k * 8, out0_d3 - 8] | min %}
      {% if k == 0 and off %}ADDBI LRD8 {{ off }} ; ADDBI LRD10 {{ off }} ;;{% endif %}
      {% if k > 0 %}{% set prev = [(k - 1) * 8, out0_d3 - 8] | min %}ADDBI LRD8 {{ off - prev }} ; ADDBI LRD10 {{ off - prev }} ;;{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; SET LR7 CR0 ;;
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
{% if false %}
{% set pack = [out0_d2, 128 // out0_d3] | min %}
plane:
{% for group in range((out0_d2 + pack - 1) // pack) %}
    {% for slot in range([pack, out0_d2 - group * pack] | min) %}{{ packedrow(slot) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planesm1 }} plane ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR1 {{ cr.rowsm1 }} last ;;
row:
    {% if out0_d3 == 32 %}MULT.VE LR0 CR1 0 LR0{% else %}MULT.RC.VV LR0 R0 0 LR0{% endif %} {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 LR6 row ;;
last:
    {% if out0_d3 == 32 %}MULT.VE LR0 CR1 0 LR0{% else %}MULT.RC.VV LR0 R0 0 LR0{% endif %} {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
done:
    HALT ;;
