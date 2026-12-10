SET LR0 CR0 ;;
{% for i in range(5) %}
{% if i %}INC LR0 1 ;;{% endif %}
LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ;;
row:
LD.MULT R0 LR0 {{ cr.in0 }} ;;
MULT.VE LR1 {{ cr.four }} 0 LR1 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.valid }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR0 ;;
INC LR0 1 ;;
BLT.S LR0 {{ cr.rows }} row ;;
SET LR0 CR0 ;;
{% for i in range(5) %}
{% if i %}INC LR0 1 ;;{% endif %}
LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ;;
{% endfor %}
SET LR0 CR0 ;;
write:
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR1 CR1 0 LR1 {{ cr.valid }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE reciprocal {{ cr.valid }}.L {{ cr.scratch_qf }}.L {{ cr.tmp2 }} LR0 ;;
INC LR0 1 ;;
BLT.S LR0 {{ cr.rows }} write ;;
SET LR0 CR0 ;;
finish:
LD.MULT R0 LR0 {{ cr.tmp2 }} ;;
MULT.VE LR1 {{ cr.half }} 0 LR1 {{ cr.valid }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
INC LR0 1 ;;
BLT.S LR0 {{ cr.rows }} finish ;;
HALT ;;
