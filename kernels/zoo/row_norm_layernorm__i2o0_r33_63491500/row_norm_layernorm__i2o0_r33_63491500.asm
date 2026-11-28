{% set q = cr.qf_scalars ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set k = (channels + 127) // 128 %}
{% macro at(r,n) %}
 {% if n == 0 %}SET {{ r }} CR0 ;;
 {% elif n == 1 %}SET {{ r }} CR1 ;;
 {% elif n <= 255 %}SET {{ r }} CR0 ;; INC {{ r }} {{ n }} ;;
 {% else %}SET {{ r }} CR0 ;;
 {% for off in range(0,n,255) %}INC {{ r }} {{ [n-off,255]|min }} ;;{% endfor %}{% endif %}
{% endmacro %}
{% macro ld(n,src=cr.tmp,reg='R0') %}
 {% if n > 1 and n <= 255 %}SET LR10 CR0 ;; INC LR10 {{ n }} ; LD.MULT {{ reg }} LR10 {{ src }} ;;
 {% else %}{{ at('LR10',n) }} LD.MULT {{ reg }} LR10 {{ src }} ;;{% endif %}
{% endmacro %}
{% macro cy(n,slot='LR0',src=cr.tmp) %}
 {% if n > 1 and n <= 255 %}SET LR10 CR0 ;; INC LR10 {{ n }} ; LD.MULT.CYCLIC LR10 {{ src }} {{ slot }} ;;
 {% else %}{{ at('LR10',n) }} LD.MULT.CYCLIC LR10 {{ src }} {{ slot }} ;;{% endif %}
{% endmacro %}
{% macro vec(op='ADD',scalar='CR1',fmt=q) %}
 MULT.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro mac(slot='LR0',op='ADD',reg='R0') %}
 MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }} ;;
{% endmacro %}
{% macro save(n,pieces=2,ds=full) %}
 {{ at('LR10',n) }} ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR10 ;;
 {% for p in range(pieces-1) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR10 ;;
 {% endfor %}
{% endmacro %}
{% macro average() %}
 {{ save(8,3) }}
 {% for i in range(3) %}{{ cy(i,'LR0',cr.scalars) }}
 {% for j in range(3) %}{{ ld(8+j) }}
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %} ;;
 {% endfor %}{% endfor %}
{% endmacro %}
{% macro product(a,b) %}
 {% for i in range(2) %}{{ cy(a+i) }}
 {% for j in range(2) %}{{ ld(b+j) }}{{ mac('LR0','ADD.FIRST' if i == 0 and j == 0 else 'ADD') }}{% endfor %}{% endfor %}
{% endmacro %}
 SET LR9 CR0 ; SET LR15 CR0 ;; INC LR15 128 ;;
 {% for tensor in [cr.gamma, cr.beta] %}
 {% set base = 0 if loop.first else 3*k %}
 SET LR4 CR0 ; {{ at('LR6',base) }}
prep_{{ loop.index }}:
 LD.MULT R0 LR4 {{ tensor }} ;;
 {{ vec('ADD.FIRST','CR1',cr.qf_gamma ~ '.L') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.affine_work }} LR6 ;;
 INC LR4 1 ; INC LR6 1 ;; {{ at('LR10',3*k) }} BLT.S LR4 LR10 prep_{{ loop.index }} ;;
 {% endfor %}
row_loop:
 # Convert output row index to the offset of the strided input view.
 SET LR10 LR9 ; SET LR7 CR0 ;;
 {% if k > 1 and rows > 128 %}
 {{ at('LR8',k*128) }}
divide_k_block:
 BLT.S LR10 LR8 divide_k ;;
 SUB LR10 LR10 LR8 ; INC LR7 128 ; B divide_k_block ;;
 {% endif %}
divide_k:
 {% if k == 1 %}SET LR7 LR10 ; B divided_k ;;
 {% else %}{{ at('LR8',k) }} BLT.S LR10 LR8 divided_k ;;
 DEC LR10 {{ k }} ; INC LR7 1 ; B divide_k ;;{% endif %}
divided_k:
 SET LR8 CR0 ; {{ at('LR10',in0_d1) }}
divide_time:
 BLT.S LR7 LR10 divided_time ;;
 SUB LR7 LR7 LR10 ; INC LR8 1 ; B divide_time ;;
divided_time:
 SET LR12 LR8 ;;
 {% for off in range(0,in0_d0,1) %}ADD LR12 LR12 LR7 ;;{% endfor %}
 SET LR4 CR0 ;;
divide_channel:
 BLT.S LR12 LR14 gathered_start ;;
 SUB LR12 LR12 LR14 ; INC LR4 {{ k }} ; B divide_channel ;;
gathered_start:
 SET LR6 CR0 ;;
gather_chunk:
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 {{ at('LR7',2*(k-1)) }} BLT.S LR6 LR7 gather_full ;;
 {{ at('LR7',channels-128*(k-1)) }} B gather_ready ;;
gather_full:
 SET LR7 LR15 ;;
gather_ready:
 {{ vec('ADD.FIRST','CR0',iq) }} ;;
gather_elem:
 BGE.S LR12 LR14 wrap_elem ;;
 B load_elem ;;
wrap_elem:
 SUB LR12 LR12 LR14 ; INC LR4 {{ k }} ;;
 BGE.S LR12 LR14 wrap_elem ;;
load_elem:
 SET LR13 LR12 ; SET LR10 LR4 ;;
lane_divide:
 BLT.S LR13 LR15 low_elem ;;
 SUB LR13 LR13 LR15 ; INC LR10 1 ; B lane_divide ;;
low_elem:
 LD.MULT R0 LR10 {{ cr.in0 }} ;;
 MULT.VE LR13 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR5 1 ; ADD LR12 LR12 LR11 ;;
 ADDBI LRD2 1 ; BLT.S LR5 LR7 gather_elem ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
 INC LR6 1 ; {{ at('LR10',2*k) }}
 BLT.S LR6 LR10 gather_chunk ;;
 {{ vec('ADD.FIRST','CR0') }} ;;
 {% for i in range(2*k) %}{{ ld(i) }}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ;;
 {% endfor %}
 {{ average() }}{{ save(11) }}{{ cy(11) }}{{ cy(12,'LR15') }}
 {% for i in range(k) %}
 {{ ld(2*i) }}{{ vec('ADD.FIRST') }} ;; {{ ld(2*i+1) }}{{ vec() }} ;;
 {% for slot in ['LR0','LR15'] %}MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;{% endfor %}
 {{ save(24+2*i,2,tail if loop.last else full) }}
 {% endfor %}
 {{ vec('ADD.FIRST','CR0') }} ;;
 {% for i in range(k) %}{% for a in range(2) %}{{ cy(24+2*i+a) }}{% for b in range(2) %}{{ ld(24+2*i+b) }}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if i == 0 and a == 0 and b == 0 %}.FIRST{% endif %} LR0 {{ full }} ;;
 {% endfor %}{% endfor %}{% endfor %}
 {{ average() }}{{ ld(3,cr.scalars) }}{{ vec() }} ;;
 {{ at('LR10',13) }} ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR10 ;;
  {{ save(16) }}
  {{ cy(13) }}{{ ld(13) }}{{ mac('LR0','ADD.FIRST') }}{{ save(18) }}
  {{ product(18,16) }}{{ save(18) }}
  {{ ld(4,cr.scalars) }}{{ vec('ADD.FIRST') }} ;;
  {{ ld(18) }}{{ vec('SUB') }} ;; {{ ld(19) }}{{ vec('SUB') }} ;;
  {{ save(18) }}
  {{ cy(18) }}{{ ld(13) }}{{ mac('LR0','ADD.FIRST') }}
  {{ cy(19) }}{{ mac() }}{{ save(18) }}
  {{ cy(18) }}{{ ld(5,cr.scalars) }}{{ mac('LR0','ADD.FIRST') }}
  {{ cy(19) }}{{ mac() }}
  {{ ld(13) }}{{ vec() }} ;; {{ save(22) }}
 {% for i in range(k) %}
 {{ cy(22) }}{{ cy(23,'LR15') }}
  {% for j in range(3) %}{{ ld(i+j*k,cr.affine_work) }}{{ mac('LR0','ADD.FIRST' if j == 0 else 'ADD') }}{{ mac('LR15') }}{% endfor %}
 {{ save(8) }}{{ product(24+2*i,8) }}
  {% for j in range(3) %}{{ ld(3*k+i+j*k,cr.affine_work) }}{{ vec() }} ;;{% endfor %}
  ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.dense }} LR9 ;;
  LD.MULT R0 LR9 {{ cr.dense }} ;;
  {{ vec('SUB') }} ; ADD LR10 LR9 {{ cr.M }} ; ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.dense }} LR10 ;;
 INC LR9 1 ;;
 {% endfor %}
 BLT.S LR9 {{ cr.M }} row_loop ;;
  SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
pack_time:
  SET LR4 LR11 ; SET LR5 CR0 ; SET LR9 CR0 ;;
pack_row:
  SET LR13 LR5 ; SET LR12 CR0 ;;
pack_pass:
  SET LR5 LR13 ;;
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ;;
  {{ vec('ADD.FIRST','CR0',q) }} ;;
  SET LR6 CR0 ;;
pack_channel:
  ADD LR10 LR4 LR12 ;;
  {% for b in range(out0_d0) %}
  {% if b %}{% for off in range(0,out0_d1*k,255) %}INC LR10 {{ [255,out0_d1*k-off]|min }} ;;{% endfor %}{% endif %}
  LD.MULT R0 LR10 {{ cr.dense }} ;;
  MULT.VE LR5 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 7 ;;
  ADDBI LRD2 1 ;;
  {% endfor %}
  INC LR5 1 ; INC LR6 1 ;;
  {% if out0_d0 %}{{ at('LR10',8) }} BLT.S LR6 LR10 pack_channel ;;{% endif %}
  BNE LR12 CR0 pack_combine ;;
  {{ save(30) }}
  SET LR12 {{ cr.M }} ; B pack_pass ;;
pack_combine:
  {{ ld(30) }}{{ vec() }} ;; {{ ld(31) }}{{ vec() }} ;;
  SET LR10 LR7 ;;
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR7 1 ; INC LR9 8 ;;
  BLT.S LR5 LR15 pack_no_wrap ;;
  SET LR5 CR0 ; INC LR4 1 ;;
pack_no_wrap:
  BLT.S LR9 LR14 pack_row ;;
  INC LR8 1 ; INC LR11 {{ k }} ;; {{ at('LR10',out0_d1) }} BLT.S LR8 LR10 pack_time ;;
 HALT ;;
