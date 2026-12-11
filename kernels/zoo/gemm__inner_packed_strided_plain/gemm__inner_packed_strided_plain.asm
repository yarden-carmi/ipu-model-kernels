{% set tiles = (s0_n + 127) // 128 %}
{% set full = cr.sizes ~ '.L' %}
{% set tail = cr.sizes ~ '.H' %}
{% set one = cr.single ~ '.L' %}
{% set q = cr.qf_affine ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set odd = in0_d2 % 2 %}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro gemm(src, first=false) %}
 MULT.RC.VE LR0 {{ src }} 0 LR0 {{ full }} {{ iq }} ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ loadw() }}{% if not first %} ; INC LR3 1{% endif %}
{%- endmacro %}
{% macro ve(op='ADD', fmt=q, ds=full) %}MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}{% endmacro %}
{% macro save(ptr, ds=full, act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }}{% endmacro %}
{% macro pair(ptr, ds=full) %}
 {{ save(ptr, ds) }} ;;
 LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
 {{ ve('SUB',q,ds) }} ; INC {{ ptr }} 1 ; {{ save(ptr,ds) }} ;;
 INC {{ ptr }} 1 ;;
{% endmacro %}
{% macro mean() %}
 SET LR11 CR0 ; SET LR13 CR0 ;;
 {{ pair('LR11',one) }}
 SET LR11 CR0 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR13 {{ cr.affine }} LR0 ;;
 INC LR11 1 ; LD.MULT R1 LR11 {{ cr.tmp }} ;;
 {% for j in range(3) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR13 1{% if not loop.last %} ; LD.MULT.CYCLIC LR13 {{ cr.affine }} LR0{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% for i in range(5) %}
 {% if not loop.first %}INC LR6 1 ; {% endif %}LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
 INC LR1 128 ; SET LR8 CR0 ; SET LR10 {{ cr.s2_rows }} ;;
{% if odd %}SET LR15 CR0 ; SET LR9 CR0 ;; INC LR9 {{ in0_d2 }} ;;{% endif %}
row:
 SET LR4 CR0 ; SET LR6 CR0 ; SET LR11 CR0 ;;
 INC LR6 {{ tiles }} ; INC LR11 12 ; DEC LR4 1 ;;
 {{ loadw() }} ;;
tile:
 {{ gemm('CR1',true) }} ; SET LR2 LR8 ; SET LR7 CR0 ;;
 INC LR7 {{ s0_k // (in0_d3 if odd else 2 * in0_d3) }}{% if odd %} ; SET LR12 LR9 ; SET LR14 LR15{% endif %} ;;
chunk:
 LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ 'LR14' if odd else 'CR0' }} ;;
 DEC LR3 1 ;;
{% for p in range(1 if odd else 2) %}{% for j in range(in0_d3 // 32) %}{% for i in range(32) %}
 {{ gemm('LR3') }}{% if not odd and p == 1 and j == in0_d3 // 32 - 1 and i == 31 %} ;; INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 chunk{% endif %} ;;
{% endfor %}{% endfor %}{% endfor %}
{% if odd %}
 DEC LR12 1 ; DEC LR7 1 ; BEQ LR12 CR1 group_end ;;
 BEQ LR14 CR0 upper_item ;;
 SET LR14 CR0 ; INC LR2 1 ; B item_done ;;
upper_item:
 INC LR14 {{ in0_d3 }} ; B item_done ;;
group_end:
 INC LR2 1 ; SET LR14 CR0 ; SET LR12 CR0 ;;
 INC LR12 {{ in0_d2 }} ;;
item_done:
 BNE LR7 CR0 chunk ;;
{% endif %}
 LD.MULT R0 LR5 {{ cr.in1 }} ;;
 {{ ve('ADD',cr.qf_in1 ~ '.L') }} ; INC LR5 1 ;;
 {{ pair('LR11') }}
 DEC LR6 1 ; BNE LR6 CR1 tile ;;
 SET LR8 LR2{% if odd %} ; SET LR9 LR12 ; SET LR15 LR14{% endif %} ;;

{# Reduce the two pieces of each summed tile, then broadcast its mean. #}
 SET LR11 CR0 ; SET LR6 CR0 ;;
 INC LR11 12 ; INC LR6 {{ tiles }} ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
sum:
 LD.MULT R0 LR11 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if tiles == 1 %}.FIRST{% endif %} LR0 {{ full }} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR11 1 ; DEC LR6 1 ; BNE LR6 CR1 sum ;;
 {{ mean() }}
 SET LR11 CR0 ;;
 INC LR11 2 ;;
 {{ pair('LR11') }}
 SET LR11 CR0 ; SET LR6 CR0 ;;
 INC LR11 12 ; INC LR6 {{ tiles }} ;;
center:
 SET LR13 CR0 ; SET LR14 LR11 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 {{ ve('ADD.FIRST') }} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ; INC LR13 2 ;;
 {{ ve() }} ; LD.MULT R0 LR13 {{ cr.tmp }} ;;
 {{ ve('SUB') }} ; INC LR13 1 ; LD.MULT R0 LR13 {{ cr.tmp }} ;;
 {{ ve('SUB') }} ;;
 {{ pair('LR14') }}
 INC LR11 1 ; DEC LR6 1 ; BNE LR6 CR1 center ;;

{# Use the leading centered piece for variance, keeping both for affine. #}
 SET LR11 CR0 ; SET LR6 CR0 ;;
 INC LR11 12 ; INC LR6 {{ tiles }} ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
var:
 LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
 BEQ LR6 CR1 var_tail ;;
{% macro square(ds, first) %}
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR11 2
{%- endmacro %}
 {{ square(full,false) }} ; DEC LR6 1 ; B var ;;
var_tail:
 {{ square(tail,tiles == 1) }} ;;
 {{ mean() }}
 LD.MULT R0 LR13 {{ cr.affine }} ; SET LR11 CR0 ;;
 {{ ve() }} ; INC LR11 4 ; {{ save('LR11',one,'rsqrt') }} ;;
 {# Refine the table result as y + y*(1 - variance*y*y)/2. #}
 INC LR11 3 ;;
 {{ pair('LR11',one) }}
 DEC LR11 5 ; LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ; INC LR11 5 ;;
 {{ pair('LR11',one) }}
 DEC LR11 2 ; LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
 INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR1 ;;
 DEC LR11 3 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 {% for j in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ one }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VV LR1 R0 0 LR0 {{ one }} {{ q }} ; ACC.ADD{% if loop.first %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {# Subtract half the product from the exact half in the constant row. #}
 DEC LR11 1 ;;
 {{ pair('LR11',one) }}
 DEC LR11 2 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ one }} {{ q }} ; ACC.SUB.FIRST ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ one }} {{ q }} ; ACC.SUB ; SET LR13 CR0 ;;
 INC LR13 {{ 6 * tiles + 4 }} ; LD.MULT R0 LR13 {{ cr.affine }} ;;
 {{ ve('ADD',q,one) }} ; {{ save('LR11',one) }} ;;
 LD.MULT R0 LR11 {{ cr.tmp }} ;;
 DEC LR11 4 ; LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ; INC LR11 4 ; {{ save('LR11',one) }} ;;

 SET LR13 CR0 ; SET LR11 CR0 ; SET LR6 CR0 ;;
 INC LR13 4 ; INC LR11 12 ; INC LR6 {{ tiles }} ;;
 DEC LR5 {{ tiles + 1 }} ;;
out_tile:
 SET LR12 CR0 ;;
 INC LR12 4 ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
 INC LR12 4 ; LD.MULT R1 LR12 {{ cr.tmp }} ;;
 DEC LR12 4 ;;
{% for j in range(3) %}
 LD.MULT.CYCLIC LR13 {{ cr.affine }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR13 1 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endfor %}
 INC LR12 1 ;;
 {{ pair('LR12') }}
 DEC LR12 2 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR1 ;;
 MULT.RC.VV LR1 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR11 1 ;;
 MULT.RC.VV LR1 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR12 LR13 ;;
 INC LR12 {{ 3 * tiles - 3 }} ; LD.MULT R0 LR12 {{ cr.affine }} ;;
{% for j in range(3) %}
 {{ ve() }}{% if not loop.last %} ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.affine }}{% endif %} ;;
{% endfor %}
 DEC LR6 1 ; BEQ LR6 CR1 out_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B out_tile ;;
out_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 INC LR5 1 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
 HALT ;;
