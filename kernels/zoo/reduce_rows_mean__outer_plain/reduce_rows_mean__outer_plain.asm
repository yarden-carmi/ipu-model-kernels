{# Reduce each channel's spatial rows into one output lane. #}
{% set blocks = (in0_d2 + 127) // 128 %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 INC LR7 127 ;;
channel:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if blocks == 1 and in0_d3 <= 128 %}
{% for group in range((in0_d3 + 31) // 32) %}
{% for j in range([32, in0_d3 - group * 32] | min) %}
{% set i = group * 32 + j %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if i == 0 %}.FIRST{% endif %} LR3 {{ cr.lastds }}.L ; INC LR2 1 {% if i + 1 < in0_d3 %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% else %}; INC LR6 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% else %}
 SET LR4 CR0 ;;
{% for b in range(blocks) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if b == 0 %}.FIRST{% endif %} LR3 {{ cr.lastds if b == blocks - 1 else cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endfor %}
 INC LR4 1 ; BLT.S LR4 {{ cr.spatialm1 }} spatial ;;
 BEQ LR0 CR0 last_spatial ;;
spatial:
{% for b in range(blocks) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.lastds if b == blocks - 1 else cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endfor %}
 INC LR4 1 ; BLT.S LR4 {{ cr.spatialm1 }} spatial ;;
last_spatial:
{% for b in range(blocks) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.lastds if b == blocks - 1 else cr.valid }}.L ; INC LR2 1 {% if not loop.last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% endif %}
{% if not (blocks == 1 and in0_d3 <= 128) %} INC LR6 1 ;; {% endif %}
 INC LR3 1 ; BLT.S LR3 LR7 not_full ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR3 CR0 ;;
 INC LR5 1 ; BLT.S LR6 {{ cr.rows }} channel ;;
 BEQ LR0 CR0 padding_check ;;
not_full:
 BLT.S LR6 {{ cr.rows }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 INC LR5 1 ;;
padding_check:
 BLT.S LR5 {{ cr.out_padded_rows }} padding ;;
 HALT ;;
padding:
 ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 INC LR5 1 ; BLT.S LR5 {{ cr.out_padded_rows }} padding ;;
 HALT ;;
