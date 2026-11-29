{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set tq = cr.qf_out0 ~ '.L' %}
{% set tileq = tq %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = (channels + 127) // 128 %}
{% macro tile(n,mode) %}
 {% for j in range(n) %}
 MULT.VE LR4 CR1 0 LR4 {{ full }} {{ iq }} ; ACC.RESHAPE LRD6 LRD8 0
 {% if loop.first %} ; SET LR8 LR2 ; SET LR9 LR3{% else %} ; ADDBI LRD8 1{% endif %}
 {% if not loop.last or mode != 'last' %} ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 LR15{% endif %}
 {% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ cr.both }}.H {{ tileq }} {{ cr.tiles }} LR13 ; INC LR13 1
 {% endif %} ;;
 {% if loop.last %}
 SET LR8 LR13 ; LD.MULT R0 LR13 {{ cr.tiles }} ;;
 MULT.VE LR4 CR1 0 LR4 {{ full }} {{ tileq }} ; ACC.SUB ; INC LR8 {{ (channels+7)//8 }} ; ACTIVATE.QUANTIZE identity {{ cr.both }}.H {{ tileq }} {{ cr.tiles }} LR8 ;;
 {% if mode != 'last' %}LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
 {% if mode == 'loop' %}BLT.S LR13 LR11 tile_loop ;;{% endif %}
 {% endif %}
 {% endfor %}
{% endmacro %}
{% macro assemble(n,ds,low=false) %}
 {% for j in range(n) %}
 MULT.VE LR4 CR1 0 LR4 {{ full }} {{ tileq }} ; ACC.RESHAPE LRD6 LRD8 0
 {% if j %} ; ADDBI LRD8 8{% else %} ; SET LR8 LR0 ; SET LR9 LR1{% endif %}
 {% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.tiles }} ; INC LR5 1{% endif %}
 {% if loop.last and not low %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ tq }} {{ cr.transposed }} LR14{% endif %} ;;
 {% endfor %}
 {% if not low %}
 LD.MULT R0 LR14 {{ cr.transposed }} ; SET LR11 CR0 ;;
 MULT.VE LR4 CR1 0 LR4 {{ full }} {{ tq }} ; ACC.SUB ; INC LR11 {{ 2*((channels+7)//8) }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ tq }} {{ cr.tiles }} LR11 ;;
 {% else %}
 SET LR11 CR0 ;; INC LR11 {{ 2*((channels+7)//8) }} ; LD.MULT R0 LR11 {{ cr.tiles }} ;;
 MULT.VE LR4 CR1 0 LR4 {{ full }} {{ tq }} ; ACC.ADD ; SET LR11 {{ cr.both }}.L ;;
 INC LR11 1 ;; ADD LR11 LR11 LR14 ;; ACTIVATE.QUANTIZE identity {{ ds }} {{ tq }} {{ cr.transposed }} LR11 ; INC LR14 1 ;;
 {% endif %}
{% endmacro %}
 SET LR4 CR0 ; SET LR12 CR0 ;;
 SET LR14 CR0 ;;
packed_plane:
 SET LR10 CR0 ;;
packed_group:
 SET LR6 LR0 ; SET LR7 LR1 ; SET LR5 LR12 ;;
 ADDB LRD6 LR10 ; SET LR11 CR0 ; SUB LR13 LR4 CR1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {% set blocks = (channels+7)//8 %}
 {% if blocks > 2 %}
 INC LR11 {{ blocks-2 }} ;;
tile_loop:
 {{ tile(8,'loop') }}
 {% elif blocks == 2 %}
 {{ tile(8,'next') }}
 {% endif %}
 {{ tile((channels-1)%8+1,'last') }}
 SET LR6 LR0 ; SET LR7 LR1 ; SET LR13 LR10 ;;
 INC LR13 7 ;;
packed_pixel:
 {% for c in range(k) %}
 SET LR5 CR0 ;; {% if c %}INC LR5 {{ c*16 }} ;{% endif %} LD.MULT R0 LR5 {{ cr.tiles }} ;;
 {{ assemble(16 if not loop.last else ((channels-1)%128+8)//8,tail if loop.last else full) }}
 SET LR5 CR0 ;; INC LR5 {{ (channels+7)//8 + c*16 }} ; LD.MULT R0 LR5 {{ cr.tiles }} ;;
 {{ assemble(16 if not loop.last else ((channels-1)%128+8)//8,tail if loop.last else full,true) }}
 {% endfor %}
 INC LR10 1 ; ADDBI LRD6 8 ; BLT.S LR10 LR13 packed_pixel ;;
 SET LR11 CR0 ;;
 INC LR11 {{ in0_d3 }} ;;
 BLT.S LR10 LR11 packed_group ;;
 INC LR12 1 ;;
 BLT.S LR12 LR15 packed_plane ;;
 SET LR13 {{ cr.both }}.L ;;
 INC LR13 1 ;;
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
 {% if not staged %}{{ encode('LR0',1) }}{% endif %}
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR0 ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {% for i in range(2) %}
  {% for slot in slots %}
  {% if not (i == 1 and loop.last) %}
  MULT.RC.VE {{ slot }} LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
 {% if i == 0 and loop.first %} ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR3{% endif %}
  {% if loop.last and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
  {% endif %}
 {% endfor %}
 {% endfor %}
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR3 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.transposed }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ tq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.transposed }} ; SET LR1 LR8 ;;
 {{ scalar('ADD.FIRST',fmt=tq) }} ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% for i in range(2) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro center_cached(ds,advance,src) %}
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ tq }} ; ACC.ADD.FIRST{% if src == 'LR15' %} ; INC LR9 1{% else %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
 LD.MULT R0 LR5 {{ cr.transposed }} ;; INC LR5 1 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ tq }} ; ACC.ADD ;;
 {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro variance(first=false,next=false) %}
 {% if true %}
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
 {% endfor %}
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1
 {% else %}
 {# Use the leading centered piece for the variance, retaining both pieces for affine. #}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }}{% if next %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %}
 {% endif %}
{% endmacro %}
{# Multiply two-piece factors using the fourth cyclic slot for the transient. #}
{% macro affine(ds,advance,prefetch=false,ready=false) %}
 {% if not prefetch %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif not ready %}SET LR10 LR11 ;;{% endif %}
 {# Multiply the hardware rsqrt by both weight pieces. #}
  {% for i in range(2) %}
   {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }}{% if not loop.last %} ; INC LR10 {{ k }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
  {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15',src='R1') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
 {{ mac('LR15') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {{ mac('LR15',src='R1') }} ;;
  {% for i in range(2) %}
   {{ scalar() }}{% if not loop.last %} ; INC LR10 {{ k }} ; LD.MULT R0 LR10 {{ cr.beta }}{% else %} ; SET LR1 LR14 ; INC LR14 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% if advance %} ; INC LR11 1{% if k <= 2 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% else %} ; INC LR2 {{ out0_d0*k }}{% endif %}{% endif %} ;;
 {% endfor %}
{% endmacro %}

 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9 ;;
row_loop:
 {% if k <= 2 %}
 SET LR5 LR2 ; SET LR9 LR7 ; SET LR6 LR2 ; {{ scalar('ADD.FIRST','CR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.transposed }} LR4 ;;
 SET LR6 {{ cr.both }}.L ;; INC LR6 1 ;; ADD LR6 LR6 LR2 ;;
 {% for i in range(k) %}
 {% set ds = tail if loop.last else full %}
 MULT.RC.VE {{ 'LR4' if loop.first else 'LR15' }} CR1 0 LR0 {{ ds }} {{ tq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ; LD.MULT R0 LR6 {{ cr.transposed }} ;;
 INC LR6 1 ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ tq }} ; AGG.SUM LR0 {{ ds }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.transposed }} LR15{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;
 {% endfor %}
 {% else %}
 SET LR5 LR2 ; SET LR9 LR7 ; SET LR6 LR2 ;;
 INC LR6 {{ k }} ;;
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
  SET LR5 {{ cr.both }}.L ;; INC LR5 1 ;; ADD LR5 LR5 LR2 ;;
  {{ encode('LR1',2) }}
  DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(k) %}{{ center_cached(tail if loop.last else full,not loop.last,'LR4' if loop.first else 'LR15') }}{% endfor %}
 {% else %}
 {{ encode('LR1',2) }}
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
 LD.MULT R0 LR0 {{ cr.epsilon }} ; SET LR1 CR0 ;;
  {{ scalar() }} ; INC LR1 8 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1{% if k <= 2 %} ; LD.MULT R0 LR0 {{ cr.gamma }}{% endif %} ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR11 CR0 ; SET LR9 LR7 ; {% if k <= 2 %}SET LR10 CR0{% else %}SET LR5 LR2{% endif %} ;;
 {% if k <= 2 %}
 {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
 {% else %}
affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} ; INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }}
 {% endif %}
 BLT.S LR2 LR13 row_loop ;;
 BGE.S LR14 LR13 finished ;;
 SUB LR2 LR2 LR13 ;;
 INC LR2 {{ k }} ; B row_loop ;;
finished:
 HALT ;;
