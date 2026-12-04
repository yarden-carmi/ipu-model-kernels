{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = (channels + 127) // 128 %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% if channels == 128 and rows % 128 == 0 %}
{# Cache the input and keep both centered pieces for the squared norm. #}
{% macro vec(op, fmt=q) %}MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{% endmacro %}
{% macro sc(slot,op,fmt=q) %}MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{% endmacro %}
{% macro mul(slot,op='ADD',reg='R0') %}MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}{% endmacro %}
{% macro quant(base,idx,fmt=q,fn='identity') %}ACTIVATE.QUANTIZE {{ fn }} {{ full }} {{ fmt }} {{ base }} {{ idx }}{% endmacro %}
{% macro avg_mul(op) %}MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}{% endmacro %}
{% macro split_sum() %}
 {{ quant(cr.tmp,'LR0') }} ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; {{ quant(cr.tmp,'LR1') }} ;;
{% endmacro %}
{% macro mean(finish) %}
 {{ split_sum() }}
 {{ avg_mul('ADD.FIRST') }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ avg_mul('ADD') }} ; {{ finish }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 INC LR4 255 ; INC LR5 128 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR3 ;;
 INC LR4 1 ; INC LR5 128 ; SET LR1 CR1 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
 SET LR8 LR1 ; INC LR5 128 ;;
 INC LR8 1 ; LD.MULT R0 LR8 {{ cr.crow }} ;;
fast_row:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR4 ; SET LR8 LR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }} ;;
 {{ split_sum() }}
 {{ sc('LR4','ADD.FIRST',iq) }} ;;
 {{ avg_mul('SUB') }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ avg_mul('SUB') }} ; {{ quant(cr.tmp,'LR0') }} ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; {{ quant(cr.tmp,'LR1') }} ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR5 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
 MULT.RC.VS LR5 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ full }} ;;
 {% for i in range(2) %}MULT.RC.VV LR5 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
 {% endfor %}
 MULT.RC.VS LR4 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR8 3 ;;
 {{ mean('LD.MULT R0 LR8 ' ~ cr.crow) }}
 {{ vec('ADD') }} ; {{ quant(cr.tmp,'LR0',q,'rsqrt') }} ;;
 SET LR8 LR0 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR8 {{ cr.gamma }} ;;
 {% for i in range(3) %}
 {{ mul('LR0','ADD.FIRST' if loop.first else 'ADD') }}{% if not loop.last %} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.gamma }}{% else %} ; {{ quant(cr.tmp,'LR0') }}{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; {{ quant(cr.tmp,'LR1') }} ;;
 LD.MULT R1 LR1 {{ cr.tmp }} ; SET LR8 CR0 ;;
 {{ mul('LR5','ADD.FIRST') }} ;;
 {{ mul('LR4') }} ;;
 {{ mul('LR5',reg='R1') }} ;;
 {{ mul('LR4',reg='R1') }} ; LD.MULT R0 LR8 {{ cr.beta }} ; ADD LR9 LR2 {{ cr.M }}.L ;;
 {% for i in range(3) %}
 {{ vec('ADD') }}{% if not loop.last %} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.beta }}{% else %} ; {{ quant(cr.stage,'LR2',oq) }}{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR2 {{ cr.stage }} ;;
 {{ vec('SUB',oq) }} ; {{ quant(cr.stage,'LR9',oq) }} ; INC LR2 1 ;;
 BLT.S LR2 {{ cr.M }}.L fast_row ;;

{# Transpose via 8x8 microtiles. Each reshape moves eight elements.
   Carry the tile's own rounding residual into the low piece as well. #}
{% macro seq(pair) %}SET LR{{ pair }} LR12 ; SET LR{{ pair + 1 }} LR12 ;; ADDBI LRD{{ pair }} 4 ;; SET LR{{ pair }} LR12{% endmacro %}
{% macro scatter() %}MULT.VE LR0 CR1 0 LR0 {{ full }} {{ oq }} ; ACC.RESHAPE LRD2 LRD4 0{% endmacro %}
 ADD LR7 LR2 {{ cr.M }}.L ;;
 SET LR8 LR7 ; ADD LR1 LR7 LR7 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ oq }} ; ACC.ADD.FIRST ;;
 {{ seq(2) }} ; SET LR13 CR0 ;;
 {{ seq(4) }} ;;
 INC LR13 16 ;;
micro_slab:
 SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 {{ cr.M }}.L ;;
micro_tile:
{% macro gather8(ptr,finish) %}
 {% for i in range(8) %}
 {{ scatter() }}{% if i %} ; ADDBI LRD4 8{% endif %} ; INC {{ ptr }} 1 {% if not loop.last %} ; LD.MULT R0 {{ ptr }} {{ cr.stage }}{% else %} ; {{ finish }}{% endif %} ;;
 {% endfor %}
{% endmacro %}
 LD.MULT R0 LR11 {{ cr.stage }} ;;
 {{ gather8('LR11',quant(cr.tmp,'LR0',oq)) }}
 ADDBI LRD4 -56 ; LD.MULT R0 LR10 {{ cr.stage }} ;;
 {{ gather8('LR10',quant(cr.stage,'LR8',oq)) }}
 LD.MULT R0 LR8 {{ cr.stage }} ;;
 {{ vec('SUB',oq) }} ; LD.MULT R0 LR0 {{ cr.tmp }} ; INC LR8 1 ; INC LR9 8 ;;
 {{ vec('ADD',oq) }} ; {{ quant(cr.stage,'LR1',oq) }} ; ADDBI LRD4 -56 ;;
 INC LR1 1 ; BLT.S LR9 {{ cr.M }}.L micro_tile ;;
 ADDBI LRD2 8 ; DEC LR13 1 ;;
 BNE LR13 CR0 micro_slab ;;
 {# The tile stores are [piece][channel group][row group]. #}
 SET LR13 CR0 ; SET LR6 {{ cr.M }}.L ; SET LR1 CR0 ;;
 {{ seq(4) }} ;;
 INC LR13 16 ; ADD LR6 LR6 {{ cr.M }}.L ;;
merge_slab:
 SET LR2 LR14 ; SET LR3 LR15 ; SET LR11 CR0 ;;
 INC LR11 8 ;;
merge_channel:
 SET LR9 LR7 ; SET LR10 {{ cr.M }}.L ;;
merge_block:
 ADD LR8 LR9 LR6 ; LD.MULT R0 LR8 {{ cr.stage }} ;;
 {% macro merge_tiles(finish) %}
 {% for i in range(16) %}
 {{ scatter() }}{% if i %} ; ADDBI LRD4 8{% endif %}{% if not loop.last %} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.stage }}{% else %} ; {{ finish }}{% endif %} ;;
 {% endfor %}
 {% endmacro %}
 {{ merge_tiles(quant(cr.tmp,'LR0',oq)) }}
 ADDBI LRD4 -120 ; SET LR8 LR9 ; LD.MULT R0 LR8 {{ cr.stage }} ;;
 {{ merge_tiles('LD.MULT R0 LR0 ' ~ cr.tmp) }}
 {{ vec('ADD',oq) }} ; {{ quant(cr.out0,'LR1',oq,act) }} ; INC LR9 16 ; DEC LR10 128 ;;
 INC LR1 1 ; ADDBI LRD4 -120 ; BLT.S CR0 LR10 merge_block ;;
 ADDBI LRD2 1 ; DEC LR11 1 ;;
 BNE LR11 CR0 merge_channel ;;
 SET LR7 LR9 ; DEC LR13 1 ;;
 BNE LR13 CR0 merge_slab ;;
 HALT ;;
{% else %}
{% macro addimm(reg,n) %}{% for i in range(n // 255) %}INC {{ reg }} 255 ;;{% endfor %}{% if n % 255 %}INC {{ reg }} {{ n % 255 }} ;;{% endif %}{% endmacro %}
{% macro at(reg,n) %}SET {{ reg }} CR0 ;; {% if n %}INC {{ reg }} {{ n }} ;;{% endif %}{% endmacro %}
{% macro save(n,pieces=2) %}{{ at('LR1',n) }}{{ encode('LR1',pieces) }}{% endmacro %}
{% macro load(n,cy=false) %}{{ at('LR1',n) }}{% if cy %}LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;{% else %}LD.MULT R0 LR1 {{ cr.tmp }} ;;{% endif %}{% endmacro %}
{% macro product(a,b,dest) %}
 SET LR7 CR0 ; SET LR10 CR0 ;;
 INC LR7 {{ a }} ; INC LR10 {{ b }} ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ mac('LR0','ADD.FIRST') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ mac('LR0') }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ; DEC LR10 1 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ mac('LR0') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% if a == 11 %}
 {{ mac('LR0') }} ; INC LR7 10 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ; DEC LR10 1 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% endif %}
 {{ mac('LR0') }} ;; {{ save(dest) }}
{% endmacro %}
{% macro scalar(op='ADD',imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro mac(slot,op='ADD',src='R0') %}
 MULT.RC.VV {{ slot }} {{ src }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro encode(reg,pieces,ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% endfor %}
{% endmacro %}
{% macro average(staged=false) %}
 {{ at('LR1',0) }}{{ encode('LR1',3) }}
 SET LR10 CR0 ;;
 {% for slot in ['LR0','LR3','LR4'] %}
 LD.MULT.CYCLIC LR10 {{ cr.crow }} {{ slot }}{% if not loop.first %} ; INC LR10 1{% endif %} ;;
 {% endfor %}
 SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for i in range(3) %}
 {% for slot in ['LR0','LR3','LR4'] %}
 MULT.RC.VE {{ slot }} LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}{% if loop.last and i < 2 %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.in0 }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR1 LR8 ;;
 {{ scalar('ADD.FIRST',fmt=iq) }} ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% for i in range(3) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro center_cached(ds,advance,src) %}
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST{% if src == 'LR15' %} ; INC LR9 1{% else %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
 {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro variance(first=false,next=false) %}
 {% if k > 2 %}
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
 {% endfor %}
  MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 2
 {% else %}
 {# Use the leading centered piece for the variance, retaining both pieces for affine. #}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }}{% if next %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %}
 {% endif %}
{% endmacro %}
{# Multiply two-piece factors using the fourth cyclic slot for the transient. #}
{% macro affine(ds,advance,prefetch=false,ready=false) %}
 {% if not prefetch %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif not ready %}SET LR10 LR11 ;;{% endif %}
 {# Multiply the hardware rsqrt by both weight pieces. #}
  {{ mac('LR0','ADD.FIRST') }} ;;
  {{ mac('LR4') }} ;;
  {{ mac('LR3') }} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
  {{ mac('LR0') }} ;;
  {{ mac('LR3') }} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
  {{ mac('LR0') }} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 DEC LR1 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15',src='R1') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
  {{ mac('LR15') }} ;;
  {{ mac('LR15',src='R1') }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
  {{ mac('LR15') }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
  LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
  {{ mac('LR15') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
  {% for i in range(3) %}
  {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR14{% if advance %} ; INC LR11 1{% if k <= 2 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% else %} ; ADD LR2 LR2 LR13{% endif %}{% endif %} ;;
  {% if loop.last %}
  LD.MULT R0 LR14 {{ cr.stage }} ; ADD LR1 LR14 {{ cr.M }}.L ;;
  {{ scalar('SUB',fmt=cr.qf_out0 ~ '.L') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR1 ;;
  LD.MULT R0 LR1 {{ cr.stage }} ;;
  {{ scalar('SUB',fmt=cr.qf_out0 ~ '.L') }} ; ADD LR1 LR1 {{ cr.M }}.L ;;
  ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR1 ;;
  INC LR14 1 ;;
  {% endif %}
 {% endfor %}
{% endmacro %}

 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9 ;;
row_loop:
 {% if k <= 2 %}
 SET LR5 LR2 ; SET LR9 LR7 ; {{ scalar('ADD.FIRST','CR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR4 ;;
 {% for i in range(k) %}
 {% set ds = tail if loop.last else full %}
 MULT.RC.VE {{ 'LR4' if loop.first else 'LR15' }} CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR15{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;
 {% endfor %}
 {% else %}
 SET LR5 LR2 ; SET LR9 LR7 ; ADD LR6 LR2 {{ cr.K }} ;;
 {{ scalar('ADD.FIRST','CR0') }} ; DEC LR6 1 ;;
 {{ sum_chunk(full,true) }} ;;
 INC LR5 1 ;;
sum_loop:
 BEQ LR5 LR6 sum_tail ;;
 {{ sum_chunk(full) }} ; INC LR5 1 ; B sum_loop ;;
sum_tail:
 {{ sum_chunk(tail) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
 {% endif %}
 {{ average(true) }}
 SET LR1 LR8 ; SET LR5 LR2 ;;
 {% if k <= 2 %}
 {{ encode('LR1',3) }}
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(k) %}{{ center_cached(tail if loop.last else full,not loop.last,'LR4' if loop.first else 'LR15') }}{% endfor %}
 {% else %}
 {{ encode('LR1',3) }}
center_loop:
 BEQ LR5 LR6 center_tail ;;
 {{ center(full,true) }}
 INC LR9 1 ; B center_loop ;;
center_tail:
 {{ center(tail,false) }}
 {% endif %}
 SET LR9 LR7 ; SET LR5 LR2 ; {{ scalar('ADD.FIRST','CR0') }}{% if k <= 2 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% if k <= 2 %}
  {% for i in range(k) %}{{ variance(loop.first,not loop.last) }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;{% endfor %}
 {% else %}
 {{ variance(true) }} ; INC LR5 1 ;;
variance_loop:
 {{ variance() }} ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop ;;
 {% endif %}
  {% if k > 2 %}LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;{% endif %}
  {{ average(k <= 2) }}
 SET LR1 CR0 ;; INC LR1 3 ;; LD.MULT R0 LR1 {{ cr.crow }} ;;
 {{ scalar() }} ;; {{ at('LR1',8) }}
 ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 {{ save(11) }}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ;; {{ save(22,1) }}
 {{ load(8,true) }}{{ load(8) }}{{ mac('LR0','ADD.FIRST') }} ;; {{ save(13) }}
 {{ product(11,13,15) }}
 {{ load(8,true) }}{{ load(15) }}{{ mac('LR0','ADD.FIRST') }} ;;
 INC LR1 1 ;; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0') }} ;; {{ save(17) }}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 {% for n in [17,18] %}{{ load(n) }}{{ scalar('SUB',imm=cr.half) }} ;;{% endfor %}
 {{ save(19,2) }}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ;; {{ save(21,1) }}
 {{ load(19,true) }}{{ at('LR1',20) }} LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 INC LR1 1 ;; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
 SET LR11 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
 INC LR7 32 ;; SET LR9 LR7 ; {% if k <= 2 %}SET LR10 CR0{% else %}SET LR5 LR2{% endif %} ;;
 {% if k <= 2 %}
 {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
 {% else %}
affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }}
 {% endif %}
 BLT.S LR2 {{ cr.M }}.L row_loop ;;
 BGE.S LR14 {{ cr.M }}.L finished ;;
 SUB LR2 LR2 {{ cr.M }}.L ;;
 ADD LR2 LR2 {{ cr.K }} ; B row_loop ;;
finished:
 {# Gather one channel from each staged row into the packed output lanes. #}
 SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 SET LR10 CR0 ;;
transpose_channel:
 SET LR2 CR0 ; SET LR3 CR0 ;;
 ADDB LRD2 LR10 ;;
 SET LR11 CR0 ;;
transpose_block:
 SET LR6 CR0 ;;
transpose_piece:
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
 MULT.EE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 ADD LR13 LR11 LR9 ;;
 BEQ LR6 LR0 transpose_prepare ;;
 ADD LR13 LR13 {{ cr.M }}.L ;;
 SET LR15 CR0 ;; INC LR15 1 ;;
 BEQ LR6 LR15 transpose_prepare ;;
 ADD LR13 LR13 {{ cr.M }}.L ;;
transpose_prepare:
 {% if rows % 128 %}
 SET LR14 CR0 ;; INC LR14 {{ rows % 128 }} ;;
 SET LR15 CR0 ;; {{ addimm('LR15',(rows - rows % 128) * k) }}
 BGE.S LR11 LR15 transpose_last_test ;;
 {% endif %}
 SET LR14 CR0 ;; INC LR14 128 ;;
transpose_last_test:
 NOP ;;
transpose_gather:
 LD.MULT R0 LR13 {{ cr.stage }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADD LR13 LR13 {{ cr.K }} ; INC LR12 1 ;;
 ADDBI LRD4 1 ;;
 BLT.S LR12 LR14 transpose_gather ;;
 BNE LR6 LR0 transpose_combine ;;
 B transpose_save_piece ;;
transpose_combine:
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD ;;
 SET LR15 CR0 ;; INC LR15 2 ;;
 BGE.S LR6 LR15 transpose_final_piece ;;
transpose_save_piece:
 ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ; INC LR6 1 ; B transpose_piece ;;
transpose_final_piece:
 {% if rows % 128 %}SET LR15 CR0 ;; {{ addimm('LR15',(rows - rows % 128) * k) }}
 BGE.S LR11 LR15 transpose_store_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B transpose_stored ;;
 {% if rows % 128 %}transpose_store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.M }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
 {% endif %}transpose_stored:
 INC LR8 1 ;; {{ addimm('LR11',128 * k) }}
 SET LR15 CR0 ;; {{ addimm('LR15',rows * k) }}
 BLT.S LR11 LR15 transpose_block ;;
 INC LR10 1 ; SET LR15 CR0 ;; INC LR15 128 ;;
 BLT.S LR10 LR15 transpose_same_chunk ;;
 SET LR10 CR0 ; INC LR9 1 ;;
transpose_same_chunk:
 SET LR15 CR0 ;; {{ addimm('LR15',channels) }}
 {# output index counts channels times row blocks #}
 SET LR14 CR0 ;; {{ addimm('LR14',(rows + 127) // 128 * channels) }}
 BLT.S LR8 LR14 transpose_channel ;;
 HALT ;;
{% endif %}
