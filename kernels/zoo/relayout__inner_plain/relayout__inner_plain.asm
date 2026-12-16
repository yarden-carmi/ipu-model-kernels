{% set chunks = (in0_d2 + 127) // 128 %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
 DEC LR1 1 ; SET LR15 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
group:
{% if chunks <= 32 %}
{% for i in range(chunks) %}
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR0 {{5 if loop.last else 1}} ; LD.MULT R0 LR0 {{cr.in0}} ;;
 {% if not loop.last %}ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;{% endif %}
{% endfor %}
{% else %}
 SET LR8 CR0 ;;
inner:
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR0 1 ; LD.MULT R0 LR0 {{cr.in0}} ; INC LR8 1 ;;
 ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; BLT.S LR8 {{cr.kchm1}} inner ;;
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR0 5 ; LD.MULT R0 LR0 {{cr.in0}} ;;
{% endif %}
 ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR9 1 ; BLT.S LR9 {{cr.last_group}} group ;;
 HALT ;;
