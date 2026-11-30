{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = (channels + 127) // 128 %}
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
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.gathered }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; ADD LR10 LR5 {{ cr.M }} ; LD.MULT R0 LR10 {{ cr.gathered }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.gathered }} ; SET LR1 LR8 ; ADD LR10 LR5 {{ cr.M }} ;;
 {{ scalar('ADD.FIRST',fmt=iq) }} ; LD.MULT R0 LR10 {{ cr.gathered }} ;;
 {{ scalar('ADD',fmt=iq) }} ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% for i in range(2) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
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
  {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }}{% if not loop.last %} ;;
  {{ mac('LR3') }} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15',src='R1') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
 {{ mac('LR15') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {% for i in range(2) %}
 {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }}{% else %} ; SET LR1 LR14 ; INC LR14 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% if advance %} ; INC LR11 1{% if k <= 2 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% else %} ; ADD LR2 LR2 LR13{% endif %}{% endif %} ;;
 {% endfor %}
{% endmacro %}

 {# Materialize the strided view, one normalized row at a time. #}
 {% set phase = namespace(period=128) %}
 {% for p in [64,32,16,8,4,2,1] %}
  {% if (rows * p) % 128 == 0 %}{% set phase.period = p %}{% endif %}
 {% endfor %}
 {% set periodic = 4 <= phase.period <= 32 and rows <= 4096 %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 INC LR3 128 ; SET LR12 CR0 ;;
 {% if periodic %}
 INC LR1 {{ phase.period }} ;;
 {% for offset in range(0, rows * phase.period // 128, 255) %}
 INC LR2 {{ [255, rows * phase.period // 128 - offset] | min }} ;;
 {% endfor %}
 {% endif %}
gather_row:
 SET LR8 LR12 ; SET LR9 LR11 ; SET LR6 CR0 ;;
 {% if periodic %}SET LR15 LR12 ;;{% endif %}
gather_chunk:
 {% if periodic %}
 {# Channels separated by one lane period use the same source lane.
    Walk each residue class with a fixed row stride and scatter to its original lanes. #}
 SET LR7 LR15 ; SET LR14 CR0 ; SET LR4 CR0 ;;
 SET LR5 CR0 ; INC LR14 1 ;;
gather_phase:
 SET LR8 LR7 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
 {% for i in range(128 // phase.period) %}
 MULT.EE LR9 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ;
 {% if not loop.first %}ADDBI LRD4 {{ phase.period }} ;{% endif %}
 {% if not loop.last %}
 ADD LR8 LR8 LR2 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
 {% else %}
 INC LR7 {{ rows // 128 }} ;;
 {% endif %}
 {% endfor %}
 INC LR9 {{ rows % 128 }} ; ADDBI LRD4 {{ phase.period - 127 }} ;;
 BLT.S LR9 LR3 gather_phase_no_carry ;;
 SUB LR9 LR9 LR3 ; INC LR7 1 ;;
 gather_phase_no_carry:
 INC LR14 1 ; BLT.S LR14 LR1 gather_phase ;;
 {# Every complete chunk advances the base by exactly rows, leaving its lane unchanged. #}
 {% for offset in range(0, rows, 255) %}
 INC LR15 {{ [255, rows - offset] | min }} ;;
 {% endfor %}
 SET LR9 LR11 ;;
 {% else %}
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
 INC LR14 1 ;;
 SET LR15 CR0 ;; INC LR15 {{ 128 - rows % 128 }} ;;
 {% set prefetch_gather = rows % 256 != 0 %}
 SET LR7 LR9 ; {% if prefetch_gather %}LD.MULT R0 LR8 {{ cr.in0 }} ;{% endif %} ;;
gather_element:
 {% if not prefetch_gather %}LD.MULT R0 LR8 {{ cr.in0 }} ;;{% endif %}
 MULT.EE LR7 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR8 {{ rows // 128 }} ; INC LR9 {{ rows % 128 }} ; BLT.S LR9 LR15 gather_no_carry ;;
 SUB LR9 LR9 LR3 ; INC LR8 1 ;;
gather_no_carry:
 {# The unused final prefetch stays in the padded input allocation. #}
 {% if prefetch_gather %}LD.MULT R0 LR8 {{ cr.in0 }} ; {% endif %}ADDBI LRD4 1 ; INC LR14 1 ; SET LR7 LR9 ; BLT.S LR14 LR3 gather_element ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.gathered }} LR10 ;;
 ADD LR7 LR10 {{ cr.M }} ; LD.MULT R0 LR10 {{ cr.gathered }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.gathered }} LR7 ;;
 INC LR10 1 ; INC LR6 128 ;;
 {% if channels > 255 %}
 {% set pieces = (channels + 127)//128 %}
 {% endif %}
 {% for chunk in [] %}{% endfor %}
 {# LR6 counts channels; compare against the compile-time channel count. #}
 {% set limit_count = 'LR14' if periodic else 'LR15' %}
 SET {{ limit_count }} {{ cr.K }} ;;
 {# Four chunks for each row, expressed as K*128 in a loop register. #}
 SET LR7 CR0 ;;
gather_make_limit:
 INC LR7 128 ; DEC {{ limit_count }} 1 ;;
 BNE {{ limit_count }} CR0 gather_make_limit ;;
 BLT.S LR6 LR7 gather_chunk ;;
 INC LR11 1 ;;
 BLT.S LR11 LR3 gather_row_advance ;;
 SET LR11 CR0 ; INC LR12 1 ;;
gather_row_advance:
 BLT.S LR10 {{ cr.M }} gather_row ;;

 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9 ;;
row_loop:
 {% if k <= 2 %}
 SET LR5 LR2 ; SET LR9 LR7 ; {{ scalar('ADD.FIRST','CR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.gathered }} LR4 ;;
 {% for i in range(k) %}
 {% set ds = tail if loop.last else full %}
 MULT.RC.VE {{ 'LR4' if loop.first else 'LR15' }} CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.gathered }} LR15{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;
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
 {{ scalar() }} ; INC LR1 4 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 INC LR1 4 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR1 CR0 ;; INC LR1 4 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR1 CR0 ;; INC LR1 8 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR1 CR0 ;; 
 INC LR1 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR1 CR0 ;; INC LR1 6 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 SET LR1 CR0 ;; INC LR1 4 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3','SUB.FIRST') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3','SUB') }} ; INC LR1 2 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 SET LR1 CR0 ;; INC LR1 4 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3','SUB') }} ; SET LR1 CR0 ;;
 INC LR1 2 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
 {{ scalar('ADD') }} ; SET LR1 CR0 ;;
 INC LR1 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0','ADD.FIRST') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 SET LR1 CR0 ;;
 INC LR1 3 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
 {{ mac('LR3','ADD.FIRST') }} ; INC LR1 4 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 SET LR1 CR0 ;; INC LR1 8 ;;
  {# The hardware rsqrt is sufficient at output precision. #}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR11 CR0 ; SET LR9 LR7 ; {% if k <= 2 %}SET LR10 CR0{% else %}SET LR5 LR2{% endif %} ;;
 {% if k <= 2 %}
 {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
 {% else %}
affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }}
 {% endif %}
 BLT.S LR2 {{ cr.M }} row_loop ;;
  BGE.S LR14 {{ cr.M }} finished ;;
  B row_loop ;;
finished:
 HALT ;;
