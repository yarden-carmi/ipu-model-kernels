{% set p = [in0_d2, [1, 128 // in0_d3] | max] | min %}
{% set chunks = (in0_d2 + p - 1) // p %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 CR0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{ cr.dsone }}.L {{ cr.qf_in0 }}.L {{ cr.zero }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.zero }} ;;
chan:
{% if chunks <= 32 %}
{% for i in range(chunks) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.tail if loop.last else cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{ cr.tail if loop.last else cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if loop.last %}; BNE {{ cr.qf_in0 }}.L {{ cr.e2_format }}.L no_correction {% endif %};;
{% endfor %}
{% else %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR9 CR0 ;;
chunk:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR9 1 ; BLT.S LR9 {{ cr.chunkloop }} chunk ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.tail }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BNE {{ cr.qf_in0 }}.L {{ cr.e2_format }}.L no_correction ;;
{% endif %}
 MULT.EE LR0 {{ cr.half }} 0 LR0 {{ cr.dsone }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
no_correction:
 INC LR6 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsone }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% for i in range(3) %}
 INC LR8 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dszero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% endfor %}
 INC LR8 1 ; BLT.S LR6 {{ cr.rows }} chan ;;
 HALT ;;
