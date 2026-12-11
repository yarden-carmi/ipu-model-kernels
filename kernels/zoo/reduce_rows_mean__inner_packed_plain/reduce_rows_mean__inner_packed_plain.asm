{# Each packed spatial row belongs to one channel. #}
{% set pack = 9 %}
{% set count = ((in0_d2 + 8) // 9) * ((pack * in0_d3 + 127) // 128) %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 INC LR7 127 ;;
channel:
{% if (in0_d2 + 8) // 9 <= 32 and (9 * in0_d3 + 127) // 128 <= 32 %}
{% set groups = (in0_d2 + 8) // 9 %}
{% set per = (9 * in0_d3 + 127) // 128 %}
{% macro gather(first, ds, more) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if first %}.FIRST{% endif %} LR3 {{ ds }}.L ; INC LR2 1 {% if more %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for g in range(groups) %}
{% for r in range(per) %}
{% if g != groups - 1 or r * 128 < ((in0_d2 - 1) % 9 + 1) * in0_d3 %}
{{ gather(g == 0 and r == 0, cr.lastds if g == groups - 1 and r == (((in0_d2 - 1) % 9 + 1) * in0_d3 - 1) // 128 else (cr.fullds if r == per - 1 else cr.valid), g != groups - 1 or r < (((in0_d2 - 1) % 9 + 1) * in0_d3 - 1) // 128) }}
{% else %}
 INC LR2 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
 INC LR6 1 ;;
{% else %}
{% if count == 1 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.lastds }}.L ; INC LR2 1 ; INC LR6 1 ;;
{% elif count == 2 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.fullds }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.lastds }}.L ; INC LR2 1 ; INC LR6 1 ;;
{% else %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR4 CR0 ;;
 BLT.S LR4 {{ cr.rowcountm1 }} first ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.lastds }}.L ; INC LR2 1 ; INC LR6 1 ;;
 BEQ LR0 CR0 store ;;
first:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.fullds }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR4 1 ;;
 BLT.S LR4 {{ cr.rowcountm1 }} more ;;
 BEQ LR0 CR0 last ;;
more:
{% if count >= 3 and count <= 32 %}
{% for i in range(count - 2) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.fullds }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR4 1 ;;
{% endfor %}
{% else %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.fullds }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.rowcountm2 }} more ;;
{% endif %}
last:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.lastds }}.L ; INC LR2 1 ; INC LR6 1 ;;
store:
{% endif %}
{% endif %}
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
 INC LR5 1 ;;
 BLT.S LR5 {{ cr.out_padded_rows }} padding ;;
 HALT ;;
