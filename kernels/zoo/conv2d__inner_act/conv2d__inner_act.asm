{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set pack = 128 // out0_d3 %}
{% macro bound(r,n) %}
 SET {{r}} CR0 ;;
 {% for x in range(0,n|abs,255) %}{{'INC' if n>0 else 'DEC'}} {{r}} {{[255,n|abs-x]|min}} ;;{% endfor %}
{% endmacro %}
{% macro stage_channel() %}
 SET LR4 LR15 ; SET LR5 CR0 ;;
 DEC LR5 1 ;;
 SET LR13 LR15 ;;
 {% for off in range(0, in0_d2 - 1, 255) %}INC LR13 {{[255,in0_d2-1-off]|min}} ;;{% endfor %}
 {{bound('LR3',127)}}
 SET LR2 LR3 ;;
 INC LR2 1 ; SET LR1 LR3 ;;
 INC LR1 2 ;;
 stage:
 {# The last sampled lane of the +1 window is 127, so only the
    current slot and its predecessor are needed. #}
 LD.MULT.CYCLIC LR4 {{cr.in0}} LR2 ;;
 {% for index in ['LR3', 'LR2', 'LR1'] %}
 MULT.RC.VE {{index}} CR1 0 LR0 {{ds}} {{qi}} ; ACC.STRIDE 64 on off LR0 ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.clean}} LR5 ; INC LR5 1 {% if loop.last %}; INC LR4 1 ; BLT.S LR4 LR13 stage{% endif %} ;;
 {% endfor %}
 SET LR15 LR4 ; SET LR5 LR12 ;;
 {{bound('LR4',-4)}}
 {{bound('LR13',out0_d2)}}
{% endmacro %}
{{bound('LR4',-4 if stride == 2 else -2)}}
{{bound('LR5',-1)}}
{{bound('LR6',-1)}}
{{bound('LR7',cout-1)}}
{{bound('LR13',out0_d2)}}
{{bound('LR14',in0_d2-1)}}
SET LR11 CR0 ; SET LR15 CR0 ;;
{{bound('LR12',-1)}}
channel:
 {% if stride == 2 %}{{stage_channel()}}{% endif %}
 SET LR8 CR0 ; SET LR9 CR0 ;;
output_y:
 SET LR1 CR0 ;;
 LD.MULT.CYCLIC LR6 {{cr.weights}} LR1 ; INC LR6 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR1 ; INC LR6 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR1 ; INC LR6 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; SET LR10 LR4 ;;
 {% for y in range(3) %}
 {% if y == 0 %}BEQ LR9 CR0 skip_{{y}} ;;{% endif %}
 {% if y == 2 %}BGE.S LR9 LR14 skip_{{y}} ;;{% endif %}
 {% if stride == 1 %}
 {{bound('LR1',128)}}
 LD.MULT.CYCLIC LR10 {{cr.in0}} LR1 ; INC LR10 1 ;;
 DEC LR1 1 ;;
 {% else %}
 LD.MULT.CYCLIC LR10 {{cr.clean}} LR1 ; INC LR10 1 ;;
 {% endif %}
 {% for x in range(3) %}
  {% if x == 0 %}LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;{% endif %}
 MULT.RC.VV LR1 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT R1 LR6 {{cr.weights}} ; INC LR6 1 ;;
  MULT.RC.VV LR1 R1 0 LR0 {{ds}} {{qi}} ; ACC.ADD {% if stride == 1 %}; LD.MULT R0 LR6 {{cr.weights}}{% elif x < 2 %}; LD.MULT.CYCLIC LR10 {{cr.clean}} LR1 ; INC LR10 1{% endif %} ; INC LR6 1 ;;
  {% if stride == 1 %}MULT.RC.VV LR1 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;{% endif %}
  {% if x < 2 %}LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;{% endif %}
 {% if stride == 1 %}INC LR1 1 ;;{% endif %}
 {% endfor %}
 {% if y != 1 %}B end_{{y}} ;;
 skip_{{y}}:
 INC LR10 {{3 if stride == 2 else 1}} ; INC LR6 9 ;;
 end_{{y}}:{% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.out_tail}}.L {{cr.qf_out0}}.L {{cr.temp}} LR5 ; INC LR5 1 ;;
 DEC LR6 30 ; INC LR8 1 ; INC LR9 {{stride}} ;;
 INC LR4 {{(3 if stride == 2 else 1)*stride}} ;;
 BLT.S LR8 LR13 output_y ;;
 {% if stride == 2 %}SET LR12 LR5 ;;{% endif %}
 INC LR6 30 ;
 {% if stride * out0_d2 < in0_d2 %}INC LR4 {{(3 if stride == 2 else 1)*(in0_d2-stride*out0_d2)}} ;{% elif stride * out0_d2 > in0_d2 %}DEC LR4 {{(3 if stride == 2 else 1)*(stride*out0_d2-in0_d2)}} ;{% endif %}
 INC LR11 1 ; BLT.S LR11 LR7 channel ;;

{# Repack adjacent spatial rows into the consumer's lane layout. #}
{{bound('LR4',-1)}}
{{bound('LR5',-1)}}
{{bound('LR6',cout * (out0_d2 // pack) - 2)}}
pack_rows:
 {{bound('LR2',pack-1)}}
 LD.MULT R0 LR2 {{cr.masks}} ; INC LR2 1 ;;
 MULT.VE LR0 CR0 0 LR0 {{ds}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
 {% for p in range(pack) %}
 SET LR8 {{cr.src_lo}} ; SET LR9 {{cr.src_hi}} ; SET LR10 {{cr.src_lo}} ;;
  SET LR11 {{cr.src_hi}} ; SET LR12 CR0 ;;
  {% if p %}ADDBI LRD10 {{p*out0_d3}} ;;{% endif %}
  LD.MULT R0 LR4 {{cr.temp}} ; INC LR4 1 ;;
 {% for chunk in range((out0_d3 + 7)//8) %}
 {% if loop.last and out0_d3 % 8 == 4 %}ADDBI LRD8 252 ; ADDBI LRD10 252 ;;{% endif %}
  MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_out0}}.L ; ACC.RESHAPE LRD8 LRD10 {{4 if loop.last and out0_d3 % 8 == 4 else 0}} ;;
  {% if not loop.last %}ADDBI LRD8 8 ; ADDBI LRD10 8 ;;{% endif %}
 {% endfor %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{cr.packed_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; BLT.S LR5 LR6 pack_rows ;;
 HALT ;;
