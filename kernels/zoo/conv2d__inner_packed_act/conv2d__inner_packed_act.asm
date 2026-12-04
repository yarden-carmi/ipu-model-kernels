{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set candidate = [1, 128 // in0_d3]|max %}
{% set pack = candidate if in0_d2 % candidate == 0 else 1 %}
{% macro bound(r,n) %}
 SET {{r}} CR0 ;;
 {% for x in range(0,n|abs,255) %}{{'INC' if n>0 else 'DEC'}} {{r}} {{[255,n|abs-x]|min}} ;;{% endfor %}
{% endmacro %}
{# Unpack each channel's packed scanlines into scratch. #}
{{bound('LR4',-1)}}
{{bound('LR5',-1)}}
{{bound('LR7',in0_d1 * (in0_d2 // pack) - 1)}}
unpack:
 SET LR1 CR0 ;;
 LD.MULT.CYCLIC LR4 {{cr.in0}} LR1 ; INC LR4 1 ;;
 {% for p in range(pack) %}
 SET LR8 {{cr.idxlo}} ; SET LR9 {{cr.idxhi}} ; SET LR10 {{cr.idxlo}} ;;
 SET LR11 {{cr.idxhi}} ;;
 {% if p %}ADDBI LRD8 {{p * in0_d3}} ;;{% endif %}
 {% for block in range((in0_d3 + 7) // 8) %}
 {% if not loop.first %}ADDBI LRD8 8 ; ADDBI LRD10 8 ;;{% endif %}
 {% set mask = 8 - in0_d3 % 8 if loop.last and in0_d3 % 8 else 0 %}
 {% if mask %}ADDBI LRD8 {{256-mask}} ; ADDBI LRD10 {{256-mask}} ;;{% endif %}
 MULT.RC.VE LR1 CR1 0 LR0 {{ds}} {{qi}} ; ACC.RESHAPE LRD8 LRD10 {{mask}} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{cr.width}}.L {{qi}} {{cr.unpacked}} LR5 ; INC LR5 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 BLT.S LR4 LR7 unpack ;;
{% macro tap(y,x) %}
 {% if x == 0 %}
 SET LR8 LR4 ;;
 {% if y == 0 %}DEC LR8 1 ;;{% elif y == 2 %}INC LR8 1 ;;{% endif %}
 {% if y == 0 %}BEQ LR2 CR0 skip_{{y}} ;;{% endif %}
 {% if y == 2 and stride == 1 %}BEQ LR2 {{cr.height}} skip_{{y}} ;;{% endif %}
 LD.MULT.CYCLIC LR8 {{cr.unpacked}} LR1 ;;
 {% endif %}
 SET LR9 LR1 ;;
 {% if x == 0 %}DEC LR9 1 ;;{% elif x == 2 %}INC LR9 1 ;;{% endif %}
 LD.MULT R0 LR6 {{cr.weights}} ;;
 {% for j in range(3) %}
 MULT.RC.VV LR9 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
 {% endfor %}
 {% if x == 2 %}B end_{{y}} ;;
 skip_{{y}}:
 INC LR6 9 ;;
 end_{{y}}:
 {% endif %}
{% endmacro %}
{% macro stage(y,x) %}
 {% if x == 0 %}
 SET LR8 LR4 ;;
 {% if y == 0 %}DEC LR8 1 ; BEQ LR2 CR0 stage_zero_{{y}} ;;{% elif y == 2 %}INC LR8 1 ; {% if in0_d2 % 2 %}BEQ LR2 {{cr.height}} stage_zero_{{y}} ;{% endif %} ;;{% endif %}
 LD.MULT.CYCLIC LR8 {{cr.unpacked}} LR1 ;;
 {% endif %}
 SET LR9 LR1 ;;
 {% if x == 0 %}DEC LR9 1 ;;{% elif x == 2 %}INC LR9 1 ;;{% endif %}
 MULT.RC.VE LR9 CR1 0 LR0 {{ds}} {{qi}} ; ACC.STRIDE 64 on off LR0 ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{qi}} {{cr.tmp}} LR10 ; INC LR10 1 ;;
 {% if x == 2 and (y == 0 or (y == 2 and in0_d2 % 2)) %}
 B stage_end_{{y}} ;;
 stage_zero_{{y}}:
 {% for i in range(3) %}
 MULT.RC.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.tmp}} LR10 ; INC LR10 1 ;;
 {% endfor %}
 stage_end_{{y}}:
 {% endif %}
{% endmacro %}
{% macro staged_tap(i) %}
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR1 ; INC LR10 1 ;;
 {% for j in range(3) %}
 LD.MULT R0 LR6 {{cr.weights}} ;;
 INC LR6 1 ; MULT.RC.VV LR1 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 DEC LR3 1 ;;
 SET LR5 CR0 ;;
channel:
 SET LR2 CR0 ;;
row:
 {% if stride == 2 %}
 SET LR10 CR0 ;; DEC LR10 1 ;;
 {% for y in range(3) %}{% for x in range(3) %}{{stage(y,x)}}{% endfor %}{% endfor %}
 SET LR10 CR0 ;; DEC LR10 1 ;;
 {% endif %}
 SET LR6 LR5 ;;
 LD.MULT.CYCLIC LR6 {{cr.weights}} LR1 ;;
 {% for j in range(3) %}
 MULT.RC.VE LR1 CR1 0 LR0 {{ds}} {{qi}} ; {{'ACC.ADD.FIRST' if j == 0 else 'ACC.ADD'}} ; INC LR6 1 {% if not loop.last %}; LD.MULT.CYCLIC LR6 {{cr.weights}} LR1{% endif %} ;;
 {% endfor %}
 {% if stride == 2 %}
 {% for i in range(9) %}{{staged_tap(i)}}{% endfor %}
 {% else %}
 {% for y in range(3) %}{% for x in range(3) %}{{tap(y,x)}}{% endfor %}{% endfor %}
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; INC LR4 {{stride}} ; INC LR2 1 ; BLT.S LR2 {{cr.height}} row ;;
 {% if stride == 2 %}INC LR4 {{in0_d2 % 2}} ;;{% endif %}
 INC LR5 30 ; BLT.S LR5 {{cr.weight_rows}} channel ;;
 HALT ;;
