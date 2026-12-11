{% set f = cr.ds_pair ~ '.L' %}
{% set tail = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set q = cr.qf_out0 ~ '.L' %}
{% set activation = act_out0 | default('identity') %}
{% set slots = ['LR0','LR1','LR2','LR3'] %}
{% macro vec(scalar='CR1', op='ADD', first=false, fmt=q) %}
MULT.VE LR0 {{ scalar }} 0 LR0 {{ f }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro setidx(reg, n) %}
 SET {{ reg }} CR0 ;;
 {% if n %}INC {{ reg }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro split(ptr, count, ds=f) %}
 {% for i in range(count) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }} ;;
 {% if not loop.last %}
 LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
 {{ vec(op='SUB') }} ; INC {{ ptr }} 1 ;;
 {% endif %}
 {% endfor %}
{% endmacro %}
{% macro save(n, count=3) %}{{ setidx('LR4',n) }}{{ split('LR4',count) }}{% endmacro %}
{% macro cyclic(ptr, slot, base=cr.tmp) %}LD.MULT.CYCLIC {{ ptr }} {{ base }} {{ slot }}{% endmacro %}
{% macro loadplanes(n, count) %}
 {{ setidx('LR4',n) }}
 {% for i in range(count) %}
 {% if not loop.first %}INC LR4 1 ; {% endif %}{{ cyclic('LR4',slots[i]) }} ;;
 {% endfor %}
{% endmacro %}
{% macro mean() %}
 {{ save(0) }}
 {{ loadplanes(0,3) }}
 SET LR4 CR0 ;;
 {% for i in range(3) %}
 {% if not loop.first %}INC LR4 1 ; {% endif %}LD.MULT R0 LR4 {{ cr.stats }} ;;
 {% for j in range(3) %}
 MULT.RC.VE {{ slots[j] }} LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {# Broadcast the scalar from lane zero without losing its expansion. #}
 {{ save(0) }}
 SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {% for j in range(3) %}
 MULT.EE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if not loop.last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro mac(slot, scalar, first=false) %}
 MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
 INC LR1 128 ; SET LR9 CR0 ; SET LR10 CR0 ;;
 ADD LR2 LR1 LR1 ;;
 ADD LR3 LR2 LR1 ;;
 {% for i in range(5) %}
 {% if i %}INC LR4 1 ;{% else %}SET LR4 CR0 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR4 ;;
 {% endfor %}
row:
 SET LR4 CR0 ; SET LR5 LR13 ; SET LR6 CR0 ;;
 INC LR6 32 ; SET LR12 LR8 ; DEC LR4 1 ;;
tile:
 {{ cyclic('LR4','LR0',cr.w) }} ; INC LR4 1 ; SET LR7 LR10 ; SET LR11 {{ cr.s0_k }} ;;
 {{ mac('LR0','CR1',true) }} ; {{ cyclic('LR4','LR1',cr.w) }} ; INC LR4 1 ;;
 {{ mac('LR1','CR1') }} ; {{ cyclic('LR4','LR0',cr.w) }} ; INC LR4 1 ;;
 {# LR9 and LR10 hold the row's initial merge cursor. #}
 SET LR3 LR9 ;;
chunk:
 LD.MULT R0 LR3 {{ cr.in0 }} ;;
 {% if s0_k % in0_d3 == 0 %}
 SET LR2 LR15 ; SUB LR11 LR11 LR15 ; SET LR7 CR0 ;;
 {% else %}
 SUB LR2 LR15 LR7 ;;
 BLE.S LR2 LR11 chunk_limit ;;
 SET LR2 LR11 ;;
chunk_limit:
 SUB LR11 LR11 LR2 ; ADD LR2 LR2 LR7 ;;
 {% endif %}
 DEC LR2 1 ; DEC LR7 1 ;;
lane:
 {{ mac('LR0','LR7') }} ; {{ cyclic('LR4','LR1',cr.w) }} ; INC LR4 1 ; INC LR7 1 ;;
 {{ mac('LR1','LR7') }} ; {{ cyclic('LR4','LR0',cr.w) }} ; INC LR4 1 ; BLT.S LR7 LR2 lane ;;
 {# The branch word also prefetched the next weight (or next tile bias). #}
 INC LR7 1 ;;
 {% if s0_k % in0_d3 != 0 %}
 BNE LR7 LR15 partial ;;
 {% endif %}
 INC LR3 1 ; SET LR7 CR0 ;;
partial:
 BNE LR11 CR0 chunk ;;
 LD.MULT R0 LR12 {{ cr.in1 }} ; DEC LR4 1 ;;
 {{ vec(fmt=qr) }} ;;
 {% if s0_n % 128 %}BEQ LR5 CR1 residual_tail ;;{% endif %}
 {{ split('LR6',3) }}
 INC LR6 1 ; INC LR12 1 ; DEC LR5 1 ; BNE LR5 CR1 tile ;;
 {% if s0_n % 128 %}
 B residual_done ;;
residual_tail:
 {{ split('LR6',3,tail) }}
residual_done:
 {% endif %}
 SET LR9 LR3 ; SET LR10 LR7 ; ADD LR2 LR1 LR1 ;;
 ADD LR3 LR2 LR1 ;;

{% macro reduction(square=false) %}
 {{ vec('CR0', first=true) }}
 ;;
 {{ setidx('LR6',32) }}
 SET LR5 LR13 ;;
reduce_{{ square }}:
 {% if not square %}
 {% for i in range(3) %}
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR6 1 ;;
 {% endfor %}
 {% else %}
 {% for i,j in [(0,0),(0,1),(0,2),(1,1),(1,2),(2,2)] %}
 {% if i == j %}{{ cyclic('LR6','LR0') }} ; SET LR4 LR6 ;; INC LR6 1 ;;{% endif %}
 {% if i != j %}INC LR4 1 ;;{% endif %}
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for rep in range(1 if i == j else 2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
 {% endfor %}
 {% endfor %}
 {% endif %}
 DEC LR5 1 ; BNE LR5 CR1 reduce_{{ square }} ;;
 {{ mean() }}
{% endmacro %}
 {{ reduction() }}
 {{ save(6) }}
 {{ loadplanes(6,3) }}
 {{ setidx('LR6',32) }}
 SET LR5 LR13 ;;
center:
 SET LR7 LR6 ;;
 {% for i in range(3) %}
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 {{ vec(first=loop.first) }} ; INC LR7 1 ;;
 {% endfor %}
 {% for i in range(3) %}
 MULT.RC.VE {{ slots[i] }} CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ;;
 {% endfor %}
 {% if s0_n % 128 %}
 BEQ LR5 CR1 center_tail ;;
 {% endif %}
 {{ split('LR6',3) }}
 INC LR6 1 ; DEC LR5 1 ; BNE LR5 CR1 center ;;
 {% if s0_n % 128 %}
 B centered ;;
center_tail:
 {{ split('LR6',3,tail) }}
centered:
 {% endif %}
 {{ reduction(true) }}
 {{ setidx('LR4',3) }}
 LD.MULT R0 LR4 {{ cr.stats }} ;;
 {{ vec() }} ;;
 {{ setidx('LR7',12) }}
 ACTIVATE.QUANTIZE rsqrt {{ f }} {{ q }} {{ cr.tmp }} LR7 ;;
 {{ save(9) }}
 {# Newton correction: r <- r + (r - v*r^3)/2. #}
 {{ loadplanes(12,1) }}
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
 {{ save(14,2) }}
 {{ loadplanes(14,2) }}
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV {{ slots[i] }} R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 {% endfor %}
 {{ save(16,2) }}
 {{ loadplanes(16,2) }}
 {{ setidx('LR4',9) }}
 {% for i in range(3) %}
 {% if not loop.first %}INC LR4 1 ; {% endif %}LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for j in range(2) %}
 MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {{ save(18,2) }}
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 {{ vec(first=true) }} ;;
 {{ vec(cr.half) }} ;;
 {{ setidx('LR4',18) }}
 {% for i in range(2) %}
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {{ vec(cr.half,'SUB') }} ; INC LR4 1 ;;
 {% endfor %}
 {{ save(12,2) }}
 {{ loadplanes(12,2) }}
 {{ setidx('LR6',32) }}
 SET LR5 LR13 ; SET LR7 CR0 ;;
normalize:
 {# Form gamma times inverse standard deviation, retaining a residual. #}
 {% for i in range(3) %}
 LD.MULT R0 LR7 {{ cr.affine }} ;;
 {% for j in range(2) %}
 MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if loop.last %} ; INC LR7 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {{ save(20) }}
 {% for i in range(3) %}
 {{ cyclic('LR6','LR2') }} ;;
 {{ setidx('LR4',20) }}
 {% for j in range(3) %}
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
 MULT.RC.VV LR2 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %} ; INC LR4 1{% if loop.last %} ; INC LR6 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% for i in range(3) %}
 LD.MULT R0 LR7 {{ cr.affine }} ;;
 {{ vec() }} ; INC LR7 1 ;;
 {% endfor %}
 {% if s0_n % 128 %}BEQ LR5 CR1 norm_tail ;;{% endif %}
 ACTIVATE.QUANTIZE {{ activation }} {{ f }} {{ q }} {{ cr.out0 }} LR8 ;;
 INC LR8 1 ; DEC LR5 1 ; BNE LR5 CR1 normalize ;;
 {% if s0_n % 128 %}
 B row_done ;;
norm_tail:
 ACTIVATE.QUANTIZE {{ activation }} {{ tail }} {{ q }} {{ cr.out0 }} LR8 ;; INC LR8 1 ;;
row_done:
 {% endif %}
 DEC LR14 1 ; BNE LR14 CR1 row ;;
 HALT ;;
