{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set gq = cr.qf_gamma ~ '.L' %}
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
{% macro at(reg,n) %}SET {{ reg }} CR0 ;; {% if n %}INC {{ reg }} {{ n }} ;;{% endif %}{% endmacro %}
{% macro load_tmp(n,cy=false) %}
 {{ at('LR1',n) }}
 {% if cy %}LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;{% else %}LD.MULT R0 LR1 {{ cr.tmp }} ;;{% endif %}
{% endmacro %}
{% macro save_tmp(n,pieces=2) %}{{ at('LR1',n) }}{{ encode('LR1',pieces) }}{% endmacro %}
{% macro product_tmp(a,b,dest) %}
 {{ at('LR7',a) }}{{ at('LR10',b) }}
 LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ mac('LR0','ADD.FIRST') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ mac('LR0') }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ; DEC LR10 1 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ mac('LR0') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% if a == 11 %}
 {{ mac('LR0') }} ; INC LR7 10 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ; DEC LR10 1 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% endif %}
 {{ mac('LR0') }} ;;{{ save_tmp(dest) }}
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
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ gq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.gathered }} ; SET LR1 LR8 ;;
 {{ scalar('ADD.FIRST',fmt=gq) }} ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% for i in range(2) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro center_cached(ds,advance,src) %}
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ gq }} ; ACC.ADD.FIRST{% if src == 'LR15' %} ; INC LR9 1{% else %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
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
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if next %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %}
 {% endif %}
{% endmacro %}
{# Multiply two-piece factors using the fourth cyclic slot for the transient. #}
{% macro affine(ds,advance,prefetch=false,ready=false) %}
 {% if not prefetch %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif not ready %}SET LR10 LR11 ;;{% endif %}
 {# Multiply the hardware rsqrt by both weight pieces. #}
  {% for i in range(2) %}{% for slot in ['LR0','LR3','LR4'] %}
   {{ mac(slot,'ADD.FIRST' if i == 0 and loop.first else 'ADD') }}{% if loop.last and i == 0 %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% elif loop.last %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
  {% endfor %}{% endfor %}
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

 {# Gather the as-strided view into channel-major rows. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
 SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
gather_row:
 SET LR12 LR10 ; SET LR7 CR0 ; SET LR4 CR0 ;;
 SET LR5 CR0 ;; {% for x in range(0,channels,255) %}INC LR5 {{ [255,channels-x]|min }} ;;{% endfor %}
initial_channel:
 BLT.S LR12 LR5 initial_row ;;
 SUB LR12 LR12 LR5 ; INC LR4 1 ; B initial_channel ;;
initial_row:
 SET LR13 CR0 ; SET LR5 CR0 ;;
 {% for x in range(0,in0_d1,255) %}INC LR5 {{ [255,in0_d1-x]|min }} ;;{% endfor %}
initial_batch:
 BLT.S LR4 LR5 gather_chunk ;;
 SUB LR4 LR4 LR5 ; INC LR13 1 ; B initial_batch ;;
gather_chunk:
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
gather_element:
 {# LR13=batch, LR4=row, LR12=channel. #}
 SET LR5 CR0 ;;
 {% set blocks = (in0_d1 + 127)//128 %}
 {% for i in range(blocks) %}ADD LR5 LR5 LR12 ;;{% endfor %}
 SET LR15 LR13 ; SET LR14 CR0 ;;
 {% for x in range(0,channels*blocks,255) %}INC LR14 {{ [255,channels*blocks-x]|min }} ;;{% endfor %}
 {% for i in range(in0_d0 - 1) %}
 BEQ LR15 CR0 batch_address_done ;;
 ADD LR5 LR5 LR14 ; DEC LR15 1 ;;
 {% endfor %}
batch_address_done:
 SET LR14 LR4 ; SET LR15 CR0 ;; INC LR15 128 ;;
lane_division:
 BLT.S LR14 LR15 lane_ready ;;
 DEC LR14 128 ; INC LR5 1 ; B lane_division ;;
lane_ready:
 LD.MULT R0 LR5 {{ cr.in0 }} ;;
 MULT.EE LR14 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 1 ; INC LR7 1 ;;
 {% set stride = in0_d0 * in0_d1 %}
 {% if stride % channels %}INC LR12 {{ stride % channels }} ;;{% endif %}
 {% for x in range(0,stride//channels,255) %}INC LR4 {{ [255,stride//channels-x]|min }} ;;{% endfor %}
 SET LR5 CR0 ;; {% for x in range(0,channels,255) %}INC LR5 {{ [255,channels-x]|min }} ;;{% endfor %}
 BLT.S LR12 LR5 channel_advanced ;;
 SUB LR12 LR12 LR5 ; INC LR4 1 ;;
channel_advanced:
 SET LR5 CR0 ;; {% for x in range(0,in0_d1,255) %}INC LR5 {{ [255,in0_d1-x]|min }} ;;{% endfor %}
 {% for i in range(in0_d0) %}
 BLT.S LR4 LR5 row_advanced ;;
 SUB LR4 LR4 LR5 ; INC LR13 1 ;;
 {% endfor %}
row_advanced:
 ADDBI LRD2 1 ;;
 SET LR5 CR0 ;; {% for x in range(0,channels,255) %}INC LR5 {{ [255,channels-x]|min }} ;;{% endfor %}
 BGE.S LR7 LR5 gather_store ;;
 SET LR5 CR0 ;; INC LR5 128 ;; BLT.S LR6 LR5 gather_element ;;
gather_store:
 ACTIVATE.QUANTIZE identity {{ full }} {{ gq }} {{ cr.gathered }} LR11 ;;
 LD.MULT R0 LR11 {{ cr.gathered }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ gq }} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ gq }} {{ cr.gathered }} LR11 ;;
 INC LR11 1 ;;
 SET LR5 CR0 ;; {% for x in range(0,channels,255) %}INC LR5 {{ [255,channels-x]|min }} ;;{% endfor %}
 BLT.S LR7 LR5 gather_chunk ;;
 INC LR8 1 ; INC LR10 {{ in0_d0 }} ;;
 SET LR5 CR0 ;; {% for x in range(0,in0_d1,255) %}INC LR5 {{ [255,in0_d1-x]|min }} ;;{% endfor %}
 BLT.S LR8 LR5 gather_row ;;
 SET LR8 CR0 ; INC LR9 1 ;; SET LR10 LR9 ;;
 SET LR5 CR0 ;; {% for x in range(0,in0_d0,255) %}INC LR5 {{ [255,in0_d0-x]|min }} ;;{% endfor %}
 BLT.S LR9 LR5 gather_row ;;
 SET LR13 CR0 ;;
count_gathered:
 BEQ LR11 CR0 counted_gathered ;;
 DEC LR11 2 ; INC LR13 1 ; B count_gathered ;;
counted_gathered:
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9 ;;
row_loop:
 {% if k <= 2 %}
 ADD LR5 LR2 LR2 ; SET LR9 LR7 ; {{ scalar('ADD.FIRST','CR0') }} ;;
 {% for i in range(k) %}
 {% set ds = tail if loop.last else full %}
 {% for part in range(2) %}
 LD.MULT R0 LR5 {{ cr.gathered }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ gq }} ; AGG.SUM{% if i == 0 and part == 0 %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR5 1{% if i == k-1 and part == 1 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;
 {% endfor %}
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
 SET LR1 LR8 ; ADD LR5 LR2 LR2 ;;
 {% if k <= 2 %}
 {{ encode('LR1',2) }}
 {% for i in range(k) %}
 LD.MULT R0 LR5 {{ cr.gathered }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ gq }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.gathered }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ gq }} ; ACC.ADD ; INC LR5 1 ; SET LR1 LR8 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for j in range(2) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ tail if i == k-1 else full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ tail if i == k-1 else full }} {{ q }} {{ cr.tmp }} LR9 ;;
 {% if not loop.last %}INC LR9 1 ;;{% endif %}
 {% endfor %}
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
 LD.MULT R0 LR0 {{ cr.epsilon }} ;;
 {{ scalar() }} ;; {{ at('LR1',8) }}
 ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 {{ save_tmp(11) }}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ;; {{ save_tmp(22,1) }}
 {{ load_tmp(8,true) }}{{ load_tmp(8) }}{{ mac('LR0','ADD.FIRST') }} ;; {{ save_tmp(13) }}
 {{ product_tmp(11,13,15) }}
 {{ load_tmp(8,true) }}{{ load_tmp(15) }}{{ mac('LR0','ADD.FIRST') }} ;;
 INC LR1 1 ;; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0') }} ;; {{ save_tmp(17) }}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 {% for n in [17,18] %}{{ load_tmp(n) }}{{ scalar('SUB',imm=cr.half) }} ;;{% endfor %}
 {{ save_tmp(19) }}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ;; {{ save_tmp(21,1) }}
 {{ at('LR1',19) }} LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
 SET LR7 CR0 ;; INC LR7 32 ;;
 SET LR11 CR0 ; SET LR9 LR7 ; SET LR10 CR0 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
 {% if k <= 2 %}
 {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
 {% else %}
affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} ; INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }}
 {% endif %}
 BGE.S LR14 LR13 finished ;;
 SET LR2 LR14 ; B row_loop ;;
finished:
 HALT ;;
