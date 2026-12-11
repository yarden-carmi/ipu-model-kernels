{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.qf_gamma ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set out_act = act_out0 | default('identity') %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% macro imm(reg,n) %}
 SET {{ reg }} CR0 ;;
 {% for b in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
 {% if (n // 2**b) % 2 %}INC {{ reg }} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro init(reg, n=0) %}
 SET {{ reg }} CR0 ;;
 {% if n %}INC {{ reg }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro vec(op='ADD', first=false, imm='CR1') %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %} ;;
{% endmacro %}
{% macro clear() %}{{ vec(first=true,imm='CR0') }}{% endmacro %}
{% macro split(reg, count) %}
 {% for p in range(count) %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% if not loop.last %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC {{ reg }} 1 ;;
 {% endif %}
 {% endfor %}
{% endmacro %}
{% macro save(n, count=2) %}{{ init('LR1',n) }}{{ split('LR1',count) }}{% endmacro %}
{% macro average() %}
 {{ save(0,3) }}
 SET LR10 CR0 ; SET LR1 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR7 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR4 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for slot in ['LR0','LR7','LR4'] %}
 {% set first = loop.first %}
 {% for j in range(3) %}
 MULT.RC.VE {{ slot }} LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if first and loop.first %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif slot != 'LR4' %} ; SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro square_sum(ds) %}
 {% for a,b in [(0,0),(0,1),(1,1)] %}
 {% if a == b %}LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;{% endif %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for j in range(2 if a != b else 1) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ ds }} ;;
 {% endfor %}
 {% if a == b %}INC LR9 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{# Multiply two residual expansions in the original accumulation order.
   Keep the right planes in Ra and stream the left ones through one slot. #}
{% macro scalar_product(a, na, b, nb, dest) %}
 SET LR1 {{ a }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR4 {{ b }} ; SET LR8 {{ dest }} ;;
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for i in range(na) %}
 {% for j in range(nb) %}
 MULT.RC.VV LR0 R{{ j }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}
 {%- if nb == 2 and i == 0 and j == 0 %} ; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.tmp }}{% endif %}
 {%- if loop.last and i + 1 < na %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %}
 {%- if loop.last and i + 1 == na %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8{% endif %} ;;
 {% endfor %}
 {% endfor %}
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
{% endmacro %}

{% macro newton(n) %}
 {{ scalar_product('LR5',n,'LR5',n,'LR7') }}
 {{ scalar_product('LR6',3,'LR7',2,'LR9') }}
 {{ scalar_product('LR5',n,'LR9',2,'LR10') }}
 SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(n) %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD
 {%- if not loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0
 {%- else %} ; SET LR1 LR10 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
 LD.MULT R0 LR5 {{ cr.tmp }} ; SET LR1 LR5 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endmacro %}

 {% if false %}
 {# The view's offset is b + B*t + B*T*c. Walk the packed backing
   stream by that channel stride, staging contiguous channel vectors. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
 SET LR11 CR0 ; SET LR10 CR0 ; SET LR9 CR0 ;;
 INC LR9 128 ;;
view_batch:
 SET LR6 LR11 ; SET LR7 CR0 ;;
view_item:
 SET LR1 CR0 ; SET LR10 LR6 ; SET LR3 CR0 ;;
 {{ imm('LR12',channels) }}
view_start:
 BLT.S LR10 LR9 view_chunk ;;
 DEC LR10 128 ; INC LR1 1 ; B view_start ;;
view_chunk:
 {{ clear() }}
 SET LR8 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
view_lane:
 {# Convert the view's flat storage offset to the padded channel-row layout. #}
 SET LR14 LR1 ; SET LR13 CR0 ;;
 {% for i in range(7) %}ADD LR14 LR14 LR14 ;;{% endfor %}
 ADD LR14 LR14 LR10 ; SET LR15 LR12 ;;
  {% for i in range(7) %}ADD LR15 LR15 LR15 ;;{% endfor %}
  view_divide_coarse:
  BLT.S LR14 LR15 view_divide_medium_setup ;;
  SUB LR14 LR14 LR15 ; INC LR13 128 ; B view_divide_coarse ;;
  view_divide_medium_setup:
  SET LR15 LR12 ;;
  {% for i in range(4) %}ADD LR15 LR15 LR15 ;;{% endfor %}
  view_divide_medium:
  BLT.S LR14 LR15 view_divide ;;
  SUB LR14 LR14 LR15 ; INC LR13 16 ; B view_divide_medium ;;
 view_divide:
 BLT.S LR14 LR12 view_divided ;;
 SUB LR14 LR14 LR12 ; INC LR13 1 ; B view_divide ;;
 view_divided:
 SET LR15 CR0 ;;
 {% for i in range((in0_d2 + 127) // 128) %}ADD LR15 LR15 LR13 ;;{% endfor %}
 BLT.S LR14 LR9 view_load ;;
 DEC LR14 128 ; INC LR15 1 ;;
 view_load:
 LD.MULT R0 LR15 {{ cr.in0 }} ;;
 MULT.EE LR14 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR8 1 ; INC LR3 1{% if rows // 128 %} ; INC LR1 {{ rows // 128 }}{% endif %} ;;
 {% if rows % 128 %}
 INC LR10 {{ rows % 128 }} ;;
 BLT.S LR10 LR9 view_no_carry ;;
 DEC LR10 128 ; INC LR1 1 ;;
view_no_carry:
 {% endif %}
 {% if channels % 128 %}
 BEQ LR3 LR12 view_store ;;
 {% endif %}
 ADDBI LRD4 1 ; BLT.S LR8 LR9 view_lane ;;
view_store:
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.normalized }} LR2 ;;
 INC LR2 1 ;;
 BLT.S LR3 LR12 view_chunk ;;
 {{ imm('LR12',in0_d0) }}
 ADD LR6 LR6 LR12 ; INC LR7 1 ;;
 {{ imm('LR12',in0_d1) }}
 BLT.S LR7 LR12 view_item ;;
 INC LR11 1 ;;
 {{ imm('LR12',in0_d0) }}
 BLT.S LR11 LR12 view_batch ;;
 {% endif %}
 {{ imm('LR13', rows * ((channels + 127) // 128)) }}
 {{ imm('LR14', 50462976) }}
 {{ imm('LR15', 117835012) }}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
 {% for i in range(5) %}
 {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
 {% endfor %}
 SET LR0 CR0 ;;
 INC LR7 128 ; SET LR4 CR0 ;;
 ADD LR4 LR7 LR7 ;;
row_loop:
 SET LR5 LR2 ; ADD LR6 LR2 {{ cr.K }} ;;
 LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {% if channels <= 1024 %}
 {% for i in range((channels + 127) // 128) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
 {% endfor %}
 {% else %}
 {{ clear() }}
 DEC LR6 1 ;;
 sum_loop:
 BEQ LR5 LR6 sum_tail ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ;;
 LD.MULT R0 LR5 {{ cr.in0 }} ; B sum_loop ;;
 sum_tail:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ tail }} ; INC LR6 1 ;;
 {% endif %}
 {{ average() }}{{ save(6,3) }}

 SET LR5 LR2 ; SET LR7 CR0 ;;
 SET LR9 CR0 ; SET LR8 CR0 ;;
 INC LR9 32 ; INC LR8 6 ; INC LR7 128 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR7 ;;
 INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR4 ;;
center_loop:
 LD.MULT R0 LR5 {{ cr.in0 }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
 {% for slot in ['LR0','LR7','LR4'] %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB
 {%- if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
 INC LR9 1 ; INC LR5 1 ;;
 BLT.S LR5 LR6 center_loop ;;

 {{ clear() }}
 {{ init('LR9',32) }}
 ADD LR5 LR2 CR1 ;;
 BGE.S LR5 LR6 variance_tail ;;
variance_loop:
 {{ square_sum(full) }}
 INC LR5 1 ;;
 BLT.S LR5 LR6 variance_loop ;;
variance_tail:
 {{ square_sum(tail) }}
 {{ average() }}
 SET LR1 CR0 ;;
 INC LR1 3 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
 {{ vec() }}
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 INC LR5 12 ; INC LR6 9 ; INC LR7 14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
 SET LR9 CR0 ; SET LR10 CR0 ;;
 INC LR9 16 ; INC LR10 18 ;;
 {{ save(9,3) }}
 {{ newton(1) }}

 SET LR5 LR2 ; ADD LR6 LR2 {{ cr.K }} ; SET LR7 CR0 ;;
 SET LR9 CR0 ; SET LR11 CR0 ; INC LR7 128 ;;
 INC LR9 32 ; SET LR1 CR0 ;;
 INC LR1 12 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR7 ;;
 ADD LR4 LR7 LR7 ;;
 ADD LR8 LR4 LR7 ;;
normalize:
 SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
 {% for i in range(3) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VV LR7 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% endif %} ;;
 {% endfor %}
 {{ save(20,3) }}
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR4 ; SET LR1 CR0 ;;
 INC LR9 1 ; INC LR1 20 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR9 1 ;;
 {% for p in range(3) %}
 MULT.RC.VV LR4 R{{ p % 2 }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R{{ (p+1) % 2 }} LR1 {{ cr.tmp }}{% else %} ; SET LR10 LR11{% endif %} ;;
 MULT.RC.VV LR8 R{{ p % 2 }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% for i in range(3) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }}{% elif channels % 128 == 0 %} ; ACTIVATE.QUANTIZE {{ out_act }} {{ full }} {{ oq }} {{ cr.out0 }} LR5{% else %} ; SET LR1 LR5 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.normalized }} LR1{% endif %} ;;
 {% endfor %}
 {% if channels % 128 == 0 %}
 INC LR5 1 ; INC LR11 1 ;;
 {% else %}
 {% for p in range(2) %}
 LD.MULT R0 LR1 {{ cr.normalized }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ADD LR1 LR1 LR13 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.normalized }} LR1{% if loop.last %} ; INC LR5 1 ; INC LR11 1{% endif %} ;;
 {% endfor %}
 {% endif %}
 BLT.S LR5 LR6 normalize ;;
 SET LR2 LR6 ; SET LR7 CR0 ;;
 INC LR7 128 ;;
 BLT.S LR2 LR13 row_loop ;;

{% if false %}
{% if packed %}
 {# Pack the leading and first correction planes in 32-row blocks. Four channels
    occupy the two column parities of the two 16-lane row parities. #}
 ADD LR2 LR13 LR13 ; SET LR0 CR0 ;;
 ADD LR2 LR2 LR2 ;;
 SET LR1 CR0 ; SET LR8 LR12 ; SET LR11 LR2 ;;
 pack_block:
 SET LR9 LR14 ; SET LR5 LR15 ; SET LR4 CR0 ;;
pack_group:
 SET LR10 LR1 ; SET LR6 CR0 ; SET LR7 LR3 ; LD.MULT R0 LR10 {{ cr.normalized }} ;;
 {% for i in range(32) %}
 {% if not loop.first %}ADDBI LRD6 {{ 18 if i % 8 == 0 else 2 }} ; {% endif %}MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 4 ; ADD LR10 LR10 {{ cr.K }}{% if not loop.last %} ; LD.MULT R0 LR10 {{ cr.normalized }}{% else %} ; BGE.S LR2 LR11 pack_lead{% endif %} ;;
 {% endfor %}
 {# Carry the leading plane's packing error into the packed correction. #}
 ADD LR7 LR2 LR13 ;;
 ADD LR7 LR7 LR13 ; LD.MULT R0 LR7 {{ cr.normalized }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; BEQ CR0 CR0 pack_store ;;
 pack_lead:
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.normalized }} LR2 ; ADD LR7 LR2 LR13 ;;
 LD.MULT R0 LR2 {{ cr.normalized }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.normalized }} LR7 ; BEQ CR0 CR0 pack_advance ;;
 pack_store:
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.normalized }} LR2 ;;
 pack_advance:
 INC LR2 1 ; ADDBI LRD4 4 ; DEC LR9 4 ;;
 SET LR6 CR0 ; INC.MODP2 LR4 CR0 8 ;;
 INC LR6 128 ;;
 BLT.S LR4 LR6 pack_group ;;
 BEQ LR9 CR0 pack_block_end ;;
 INC LR1 1 ; SET LR5 LR15 ; SET LR4 CR0 ; BEQ CR0 CR0 pack_group ;;
pack_block_end:
 SUB LR1 LR10 {{ cr.K }} ; DEC LR8 32 ;;
 INC LR1 1 ;;
 SET LR7 CR0 ;;
 INC LR7 32 ;;
 BGE.S LR8 LR7 pack_block ;;
 ADD LR7 LR13 LR13 ;;
 ADD LR7 LR7 LR7 ;;
  BGE.S LR7 LR2 pack_complete ;;
 SUB LR2 LR7 LR13 ; SET LR1 LR13 ; SET LR8 LR12 ; BEQ CR0 CR0 pack_block ;;
 pack_complete:
 {# Count four-channel groups in the output traversal. #}
 SET LR8 LR14 ; SET LR14 CR0 ;;
pack_count:
 DEC LR8 4 ; INC LR14 1 ;;
 BLT.S CR0 LR8 pack_count ;;
{% endif %}

 {# Transpose the leading value and its corrections before final output rounding. #}
{% macro scatter() %}
 MULT.EE LR4 CR1 0 LR15 {{ full }} {{ q }} ; ACC.RESHAPE LRD14 LRD10 7
{%- endmacro %}
 {# Full tiles have two packed planes. Dispatch channel parity once and
    advance the packed pointer by four 32-row blocks after each store. #}
 {% set parities = [('on','on'),('on_inv','on'),('on','on_inv'),('on_inv','on_inv')] %}
 {% macro unpack(h,v,lead=false) %}
 {% for j in range(4) %}
 {% if not loop.first %}INC LR10 1 ; {% endif %}MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.STRIDE 16 {{ h }} {{ v }} LR10
 {%- if not loop.last %} ; ADD LR6 LR6 LR14 ; LD.MULT R0 LR6 {{ cr.normalized }}
 {%- elif lead %} ; ADD LR11 LR6 LR14 ; LD.MULT R0 LR8 {{ cr.tmp }}
 {%- else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8{% endif %} ;;
 {% endfor %}
 {% endmacro %}
 {% macro gather(p) %}
 SET LR6 LR2 ; SET LR8 LR7 ; SET LR11 CR0 ;;
 {% for i in range(p) %}ADD LR6 LR6 LR13 ;;{% endfor %}
 {% if p == 2 %}
 BGE.S LR7 LR3 gather_start{{ p }} ;;
 MULT.VE LR15 CR0 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 {% endif %}
gather_start{{ p }}:
 {# Scatter the first row at slot zero. Peel the last row to avoid
    reading beyond the tile (or the allocation) in the pipelined loop. #}
 LD.MULT R0 LR6 {{ cr.normalized }} ; DEC LR8 2 ;;
 {{ scatter() }} ; ADD LR6 LR6 {{ cr.K }} ; BLT.S LR8 CR0 gather_done{{ p }} ;;
 LD.MULT R0 LR6 {{ cr.normalized }} ; BEQ LR8 CR0 gather_last{{ p }} ;;
gather{{ p }}:
 {{ scatter() }} ; LD.MULT R0 LR6 {{ cr.normalized }} ; ADDBI LRD10 1 ; ADD LR6 LR6 {{ cr.K }} ; DEC LR8 1 ; BLT.S CR1 LR8 gather{{ p }} ;;
gather_last{{ p }}:
 {{ scatter() }} ; ADDBI LRD10 1 ; ADD LR6 LR6 {{ cr.K }} ;;
gather_done{{ p }}:
{% endmacro %}

 {{ init('LR2') }}{{ init('LR15') }}{{ init('LR3',64) }}
batch:
 SET LR4 CR0 ; SET LR1 LR2 ; SET LR9 CR0 ;;
 channel:
  SET LR2 LR1 ; SET LR5 LR12 ;;
 {% if packed %}
 ADD LR11 LR13 LR13 ; SET LR7 {{ cr.K }} ; SET LR8 CR0 ;;
 ADD LR11 LR11 LR11 ; INC.MODP2 LR8 LR4 2 ; SET LR10 CR0 ;;
 ADD LR11 LR11 LR9 ;;
 {% for i in range(7) %}ADD LR7 LR7 LR7 ;;{% endfor %}
 {% for h,v in parities %}
 BEQ LR8 LR10 full_tile{{ loop.index0 }}{% if not loop.last %} ; INC LR10 1{% endif %} ;;
 {% endfor %}
 {% for h,v in parities %}
 full_tile{{ loop.index0 }}:
 SUB LR6 LR11 LR13 ; SET LR10 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR6 {{ cr.normalized }} ;;
 {{ unpack(h,v) }}
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
 SET LR6 LR11 ; SET LR10 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR6 {{ cr.normalized }} ;;
 {{ unpack(h,v,true) }}
 MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ out_act }} {{ full }} {{ oq }} {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; SUB LR5 LR5 LR3 ; ADD LR2 LR2 LR7 ;;
 BGE.S LR5 LR3 full_tile{{ loop.index0 }} ;;
 BEQ CR0 CR0 full_tiles_done ;;
 {% endfor %}
 full_tiles_done:
 SET LR6 LR2 ; BEQ LR5 CR0 channel_done ;;
 {% endif %}
tile:
 SET LR7 LR3 ; SET LR10 CR0 ;;
 BGE.S LR5 LR3 tile_ready ;;
 SET LR7 LR5 ;;
tile_ready:
 {# Partial tiles have a smaller dynamic range and need the extra residual. #}
 {% for p in [2,1,0] %}
 {% if p == 2 %}
 BLT.S LR7 LR3 low_plane ;;
 MULT.VE LR15 CR0 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ; BEQ CR0 CR0 gather_done2 ;;
 low_plane:
 {% endif %}
 {{ gather(p) }}
 {% if not loop.first %}
 {% for r in range(2 if p == 0 else 1) %}
 {{ init('LR8',r) }}
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ;;
 {% endfor %}
 {% endif %}
 {% if not loop.last %}
 {{ init('LR8') }}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
 {% if p == 1 %}
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
 {% endif %}
 {% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE {{ out_act }} {{ full }} {{ oq }} {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; SUB LR5 LR5 LR7 ;;
 SET LR2 LR6 ;;
  BLT.S CR0 LR5 tile ;;
 channel_done:
 {% if packed %}
 INC.MODP2 LR4 CR1 7 ; SET LR8 CR0 ;;
 INC.MODP2 LR8 LR4 2 ;;
 BNE LR8 CR0 channel ;;
 INC LR9 1 ;;
 {% else %}
 INC LR9 1 ; INC.MODP2 LR4 CR1 7 ;;
 {% endif %}
 BNE LR4 CR0 same_chunk ;;
 INC LR1 1 ;;
same_chunk:
 BLT.S LR9 LR14 channel ;;
 SUB LR2 LR6 {{ cr.K }} ;;
 INC LR2 1 ;;
 BLT.S LR2 LR13 batch ;;
 HALT ;;
{% endif %}

{% if false %}
{# Stream each residual plane in logical item order, carrying only the
   source and destination lane cursors across packed row boundaries. #}
{% set packed_rows = out0_d0 * ((out0_d1 + 3) // 4) * ((4 * channels + 127) // 128) %}
{% set partial = out0_d1 % 4 %}
{% set pad_rows = (4 * channels + 127) // 128 - (partial * channels + 127) // 128 %}
{% macro packed_store(p) %}
 {% if p < 2 %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR2 ;;
 {% else %}
 LD.MULT R0 LR2 {{ cr.tmp }} ;;
 {{ imm('LR10',packed_rows) }}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ADD LR10 LR2 LR10 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ out_act }} {{ full }} {{ oq }} {{ cr.out0 }} LR2 ;;
 {% endif %}
 INC LR2 1 ;;
{% endmacro %}
 SET LR1 CR0 ; SET LR2 CR0 ;;
{% for p in range(3) %}
 {% if p == 2 %}SET LR2 CR0 ;;{% endif %}
 {% if p == 0 %}ADD LR1 LR13 LR13 ;;{% elif p == 1 %}SET LR1 LR13 ;;{% else %}SET LR1 CR0 ;;{% endif %}
 {{ imm('LR12',out0_d1) }}
 SET LR9 CR0 ;;
 {{ clear() }}
pack_item{{ p }}:
 SET LR3 {{ cr.K }} ;;
pack_chunk{{ p }}:
 SET LR8 CR0 ;;
 LD.MULT R0 LR1 {{ cr.normalized }} ;;
pack_segment{{ p }}:
 SET LR10 CR0 ; SET LR11 CR0 ;;
 INC LR10 128 ; INC LR11 128 ;;
 {% if channels % 128 %}
 BNE LR3 CR1 pack_size{{ p }} ;;
 DEC LR10 {{ 128 - channels % 128 }} ;;
 pack_size{{ p }}:
 {% endif %}
 SUB LR10 LR10 LR8 ; SUB LR11 LR11 LR9 ;;
 BGE.S LR11 LR10 pack_count{{ p }} ;;
 SET LR10 LR11 ;;
pack_count{{ p }}:
 SET LR4 LR14 ; SET LR5 LR15 ; SET LR6 LR14 ;;
 SET LR7 LR15 ;;
 ADDB LRD4 LR8 ; ADDB LRD6 LR9 ;;
 SET LR11 CR0 ;;
 INC LR11 8 ;;
 BLT.S LR10 LR11 pack_scalar{{ p }} ;;
pack_eight{{ p }}:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 0 ; DEC LR10 8 ; INC LR8 8 ; INC LR9 8 ;;
 ADDBI LRD4 8 ; ADDBI LRD6 8 ; BGE.S LR10 LR11 pack_eight{{ p }} ;;
pack_scalar{{ p }}:
 BEQ LR10 CR0 pack_segment_done{{ p }} ;;
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ; ADDB LRD4 LR8 ;;
 ADDB LRD6 LR9 ;;
pack_one{{ p }}:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 7 ; DEC LR10 1 ; INC LR8 1 ; INC LR9 1 ;;
 ADDBI LRD4 1 ; ADDBI LRD6 1 ; BLT.S CR0 LR10 pack_one{{ p }} ;;
pack_segment_done{{ p }}:
 SET LR11 CR0 ;;
 INC LR11 128 ;;
 BLT.S LR9 LR11 pack_check_source{{ p }} ;;
 {{ packed_store(p) }}
 SET LR9 CR0 ;;
 {{ clear() }}
 {% if p == 2 %}LD.MULT R0 LR1 {{ cr.normalized }} ;;{% endif %}
pack_check_source{{ p }}:
 {% if channels % 128 %}
 BNE LR3 CR1 pack_source_limit{{ p }} ;;
 DEC LR11 {{ 128 - channels % 128 }} ;;
 pack_source_limit{{ p }}:
 {% endif %}
 BLT.S LR8 LR11 pack_segment{{ p }} ;;
 INC LR1 1 ; DEC LR3 1 ;;
 BLT.S CR0 LR3 pack_chunk{{ p }} ;;
 DEC LR12 1 ;;
 {% if partial or (4 * channels) % 128 %}
 BNE LR12 CR0 pack_next{{ p }} ;;
 {% if (partial or 4) * channels % 128 %}{{ packed_store(p) }}{% endif %}
 {% if partial and pad_rows %}
 {{ imm('LR3',pad_rows) }}
 pack_padding{{ p }}:
 {{ clear() }}{{ packed_store(p) }}
 DEC LR3 1 ; BLT.S CR0 LR3 pack_padding{{ p }} ;;
 {% endif %}
 SET LR9 CR0 ;;
 {{ clear() }}
 {{ imm('LR12',out0_d1) }}
 pack_next{{ p }}:
 {% if (4 * channels) % 128 %}
 SET LR11 CR0 ;;
 INC.MODP2 LR11 LR12 2 ;;
 {% if partial %}SET LR10 CR0 ;; INC LR10 {{ partial }} ;;{% endif %}
 BNE LR11 {{ 'LR10' if partial else 'CR0' }} pack_group_done{{ p }} ;;
 BEQ LR9 CR0 pack_group_done{{ p }} ;;
 {{ packed_store(p) }}
 SET LR9 CR0 ;;
 {{ clear() }}
 pack_group_done{{ p }}:
 {% endif %}
 {% endif %}
 SET LR11 LR13 ;;
 {% for j in range(2-p) %}ADD LR11 LR11 LR13 ;;{% endfor %}
 BLT.S LR1 LR11 pack_item{{ p }} ;;
{% endfor %}
 HALT ;;
{% endif %}

 {% if channels % 128 == 0 %}
 HALT ;;
 {% else %}
 SET LR1 CR0 ;;
output_direct:
 ADD LR2 LR1 LR13 ; ADD LR3 LR2 LR13 ; LD.MULT R0 LR3 {{ cr.normalized }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.normalized }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.normalized }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ out_act }} {{ full }} {{ oq }} {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;; BLT.S LR1 LR13 output_direct ;;
 HALT ;;
 {% endif %}
 {% if false %}
 {# Gather the batch-major normalized rows into channel-major packed output. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
 SET LR9 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
output_channel:
 SET LR2 LR1 ;;
 {{ imm('LR5', out0_d1) }}
output_tile:
 {% for p in [2, 1, 0] %}
 SET LR8 LR2 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 SET LR7 LR5 ;;
 {{ imm('LR3', 128 // out0_d0) }}
 BLT.S LR7 LR3 tile_count{{ p }} ;;
 SET LR7 LR3 ;;
tile_count{{ p }}:
 MULT.VE LR15 CR0 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
output_time{{ p }}:
 SET LR6 LR8 ; SET LR12 CR0 ;;
 {% for i in range(p) %}ADD LR6 LR6 LR13 ;;{% endfor %}
output_batch{{ p }}:
 LD.MULT R0 LR6 {{ cr.normalized }} ;;
 MULT.EE LR4 CR1 0 LR15 {{ full }} {{ q }} ; ACC.RESHAPE LRD14 LRD10 7 ;;
 ADDBI LRD10 1 ;;
 {{ imm('LR3', out0_d1 * ((channels + 127) // 128)) }}
 ADD LR6 LR6 LR3 ; INC LR12 1 ;;
 {{ imm('LR3', out0_d0) }}
 BLT.S LR12 LR3 output_batch{{ p }} ;;
 ADD LR8 LR8 {{ cr.K }} ; DEC LR7 1 ;;
 BLT.S CR0 LR7 output_time{{ p }} ;;
 {% if p < 2 %}
 SET LR3 CR0 ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
 MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ;;
 {% endif %}
 {% if p > 0 %}
 SET LR3 CR0 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR3 ;;
 {% else %}
   ACTIVATE.QUANTIZE {{ out_act }} {{ full }} {{ oq }} {{ cr.out0 }} LR0 ;;
  INC LR0 1 ;;
  {% endif %}
 {% endfor %}
 SET LR2 LR8 ;;
 {{ imm('LR3', 128 // out0_d0) }}
  SUB LR5 LR5 LR3 ;;
  BLT.S CR0 LR5 output_tile ;;
 {% if out0_d1 % 64 and out0_d1 % 64 <= 32 %}
 MULT.VE LR15 CR0 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
  ACTIVATE.QUANTIZE {{ out_act }} CR0.L {{ oq }} {{ cr.out0 }} LR0 ;;
 INC LR0 1 ;;
 {% endif %}
  INC LR9 1 ; INC.MODP2 LR4 CR1 7 ;;
  BNE LR4 CR0 output_same_chunk ;;
 INC LR1 1 ;;
output_same_chunk:
  {{ imm('LR3', channels) }}
  BLT.S LR9 LR3 output_channel ;;
  HALT ;;
 {% endif %}
