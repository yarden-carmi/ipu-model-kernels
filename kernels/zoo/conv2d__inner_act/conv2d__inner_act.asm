{% set qi = cr.qf_in0 ~ '.L' %}
{% macro tap(dy, dx) %}
 SET LR10 LR4 ; SET LR11 LR3 ; SET LR13 CR0 ;;
 {% if dy < 0 %}DEC LR10 1 ;;{% elif dy > 0 %}INC LR10 1 ;;{% endif %}
 {% if dx < 0 %}DEC LR11 1 ;;{% elif dx > 0 %}INC LR11 1 ;;{% endif %}
 BLT.S LR10 LR1 skip_{{dy+1}}_{{dx+1}} ;;
 BGE.S LR10 LR2 skip_{{dy+1}}_{{dx+1}} ;;
 BLT.S LR11 CR0 skip_{{dy+1}}_{{dx+1}} ;;
 BGE.S LR11 {{cr.width}} skip_{{dy+1}}_{{dx+1}} ;;
 LD.MULT R0 LR10 {{cr.in0}} ; INC LR13 {{ [0,16,32,48,64,80,96,112,1][(dy+1)*3+dx+1] }} ;;
 MULT.RC.VE LR13 LR11 0 LR15 {{cr.full}}.L {{qi}} ; AGG.SUM LR6 {{cr.one}}.L ;;
 MULT.RC.VE LR13 LR11 0 LR15 {{cr.full}}.L {{qi}} ; AGG.SUM LR6 {{cr.one}}.L ; ADD LR13 LR13 LR12 ;;
 skip_{{dy+1}}_{{dx+1}}:
{% endmacro %}
 SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 SET LR9 CR0 ; SET LR15 CR0 ; SET LR12 CR0 ;;
 INC LR12 128 ;;
pixel:
 LD.MULT.CYCLIC LR0 {{cr.weights}} LR15 ; SET LR5 CR0 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR15 ;;
 INC LR5 1 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{qi}} ; ACC.ADD ; SET LR1 CR0 ; SET LR6 CR0 ;;
channel:
 SET LR2 LR1 ; ADD LR4 LR1 LR9 ;;
 ADD LR2 LR2 {{cr.height}} ;;
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR15 ;;
 INC LR5 1 ;;
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR12 ;;
 INC LR5 1 ;;
 SET LR3 LR8 ;;
 {% for dy in [-1,0,1] %}{% for dx in [-1,0,1] %}{{tap(dy,dx)}}{% endfor %}{% endfor %}
 ADD LR1 LR1 {{cr.height}} ; INC LR6 1 ;;
 BLT.S LR6 {{cr.channels}} channel ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR8 {{stride}} ;;
 INC LR7 1 ;;
 BLT.S LR8 {{cr.width}} pixel ;;
 SET LR8 CR0 ; INC LR9 {{stride}} ;;
 BLT.S LR9 {{cr.height}} pixel ;;
 HALT ;;
