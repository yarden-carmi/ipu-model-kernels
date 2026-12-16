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
{% if false %}
{% set pack = [out0_d2, 128 // out0_d3] | min %}
plane:
{% for group in range((out0_d2 + pack - 1) // pack) %}
    {% for slot in range([pack, out0_d2 - group * pack] | min) %}{{ packedrow(slot) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planesm1 }} plane ;;
{% else %}
{% if 1 < (out0_d3 + 127) // 128 <= 32 %}
{% macro stream(ds, prefetch=true, control='') %}
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1{% endif %} ; INC LR2 1 {% if control %}; {{ control }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 CR0 ; BEQ LR3 {{ lr.groupsm1 }} final_group ;;
stream_group:
{% for i in range((out0_d3 + 127) // 128 - 1) %}
    {{ stream(cr.ds_pair ~ '.H') }}
{% endfor %}
    {{ stream(cr.ds_pair ~ '.L', true, 'INC LR3 1 ; BLT.S LR3 ' ~ lr.groupsm2 ~ ' stream_group') }}
final_group:
{% for i in range((out0_d3 + 127) // 128 - 1) %}
    {{ stream(cr.ds_pair ~ '.H') }}
{% endfor %}
    {{ stream(cr.ds_pair ~ '.L', false) }}
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 CR1 ; BEQ LR1 {{ cr.rowsm1 }} last ;;
row:
    BEQ LR3 {{ cr.chunks }} tail_row ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR1 LR6 row ;;
    B last ;;
tail_row:
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; SET LR3 CR1 ; BLT.S LR1 LR6 row ;;
last:
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
{% endif %}
done:
    HALT ;;
