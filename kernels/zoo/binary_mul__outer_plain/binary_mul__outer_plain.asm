{# out = in * 0.125 (scalar). in0 and out0 share one layout (d2 on the lanes, rows [0, 3, 1]): row k of in -> row k of out.
   Rows run flat: per group (d0, d3, d1) chunks-1 full rows (128 lanes active), then the tail row (ds(last) active).
   One word per row: the word multiplies the row loaded by the word before and loads the next one.
   LR operands of a word are read after its own INC: the load and ACTIVATE both see LR1 = k + 1 for row k, so
   out0's base is one row back (CR3 - 1). The last row is multiplied without a load. groups >= 2. #}
{% macro fullw(label) %}
{{ label }}:
    MULT.VE LR0 {{ cr.mul_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 LR8 {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 {{ cr.groups_m2 }} ;;
    SET LR8 {{ cr.full_last }} ; SET LR9 {{ cr.full_rows }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR9 CR0 tailonly ;;
{{ fullw('full') }}
tail:
    MULT.VE LR0 {{ cr.mul_scale }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR6 1 ; SET LR5 CR0 ; BLT.S LR6 LR7 full ;;
{{ fullw('epif') }}
    MULT.VE LR0 {{ cr.mul_scale }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
tailonly:
    MULT.VE LR0 {{ cr.mul_scale }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 LR7 tailonly ;;
    MULT.VE LR0 {{ cr.mul_scale }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
