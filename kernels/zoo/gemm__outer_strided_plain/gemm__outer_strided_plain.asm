{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro planes(scalar,first=false) %}
{% for p in range(2) %}
 MULT.RC.VE LR0 {{scalar}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ; SET LR8 CR0 ;;
 DEC LR5 1 ;;
 {{number('LR11', out0_d0 * out0_d2 * out0_d3)}}
 {{number('LR12', (out0_d1 + 127) // 128)}}
 {{number('LR15', 128)}}
row:
 SET LR4 CR0 ; SET LR10 LR12 ;;
tile:
 SET LR1 LR8 ; SET LR2 LR6 ; SET LR3 LR7 ;;
 LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
 {{planes('CR1',true)}}
 SET LR9 {{cr.k}} ;;
dot:
 LD.MULT R0 LR2 {{cr.in0}} ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; ADD LR3 LR3 {{cr.remstep}} ; ADD LR2 LR2 {{cr.rowstep}} ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; DEC LR9 1 ; BEQ LR9 CR1 end_dot ;;
 ADD LR1 LR1 {{cr.lanestep}} ;;
 BLT.S LR3 {{cr.dim}} no_rem_carry ;;
 SUB LR3 LR3 {{cr.dim}} ; SUB LR2 LR2 {{cr.blockrows}} ; INC LR1 1 ;;
no_rem_carry:
 BLT.S LR1 LR15 dot ;;
 SUB LR1 LR1 LR15 ; INC LR2 1 ; B dot ;;
end_dot:
 DEC LR10 1 ; BEQ LR10 CR1 last_tile ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
 DEC LR11 1 ; BEQ LR11 CR1 done ;;
 INC LR7 1 ; ADD LR6 LR6 {{cr.pitch}} ;;
 BLT.S LR7 {{cr.dim}} row ;;
 SET LR7 CR0 ; SUB LR6 LR6 {{cr.blockrows}} ; INC LR8 1 ;;
 BLT.S LR8 LR15 row ;;
 SET LR8 CR0 ; INC LR6 1 ; B row ;;
done:
 HALT ;;
