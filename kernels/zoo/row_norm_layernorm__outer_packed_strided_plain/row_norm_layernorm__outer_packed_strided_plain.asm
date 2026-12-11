{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = (channels + 127) // 128 %}
{% set step = 'LR13' %}
{% set stage = 32 + 2*k %}
{% macro inputptr() %}{{number('LR1',stage)}} ADD LR5 LR5 LR1 ;; ADD LR5 LR5 {{cr.M}} ;; ADD LR5 LR5 {{cr.M}} ;; ADD LR5 LR5 {{cr.M}} ;;{% endmacro %}
{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro scalar(op='ADD',imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro mac(slot,op='ADD',src='R0') %}
 MULT.RC.VV {{ slot }} {{ src }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro product(a,na,b,nb,dest) %}
 SET LR1 {{ a }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR4 {{ b }} ; SET LR8 {{ dest }} ;;
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for i in range(na) %}{% for j in range(nb) %}
 MULT.RC.VV LR0 R{{ j }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if nb == 2 and i == 0 and j == 0 %} ; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.tmp }}{% endif %}{% if loop.last and i + 1 < na %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %}{% if loop.last and i + 1 == na %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8{% endif %} ;;
 {% endfor %}{% endfor %}
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
{% endmacro %}
{% macro newton(n) %}
 {{ product('LR5',n,'LR5',n,'LR7') }}
 {{ product('LR6',3,'LR7',2,'LR9') }}
 {{ product('LR5',n,'LR9',2,'LR10') }}
 SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(n) %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if not loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% else %} ; SET LR1 LR10 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
 LD.MULT R0 LR5 {{ cr.tmp }} ; SET LR1 LR5 ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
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
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 {% for i in range(3) %}
 SET LR1 CR0 ;; {% if i %}INC LR1 {{ i }} ;;{% endif %} LD.MULT.CYCLIC LR1 {{ cr.crow }} LR0 ;;
 SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for j in range(3) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.tmp }} ; SET LR1 LR8 ;;
 {{ scalar('ADD.FIRST',fmt=iq) }} ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% for i in range(3) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro center_cached(ds,advance,src) %}
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST{% if src == 'LR15' %} ; INC LR9 1 ; SET LR1 LR8{% else %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
 {% if src == 'LR15' %}INC LR1 1 ;;{% endif %}
 {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro variance(first=false,next=false) %}
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
 {% endfor %}
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1
{% endmacro %}
{% macro input_store(ds) %}
 ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR8 ; ADD LR13 LR8 {{cr.M}} ;;
 LD.MULT R0 LR8 {{cr.tmp}} ;;
 {{scalar('SUB',fmt=iq)}} ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR13 ;;
{% endmacro %}
{# Multiply two-piece factors using the fourth cyclic slot for the transient. #}
{% macro affine(ds,advance,prefetch=false,ready=false) %}
 {% if not prefetch %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif not ready %}SET LR10 LR11 ;;{% endif %}
 {# Multiply the hardware rsqrt by both weight pieces. #}
  {% for i in range(3) %}
    {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }} ;;
   {{ mac('LR4') }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15',src='R1') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
 {{ mac('LR15') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
  {% for i in range(3) %}
     {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
   {% endfor %}
     ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR14 ;;
     LD.MULT R0 LR14 {{ cr.tmp }} ; ADD LR1 LR14 {{ cr.M }} ;;
     {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
     LD.MULT R0 LR1 {{cr.tmp}} ;;
     ADD LR1 LR1 {{cr.M}} ;;
     {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ; INC LR14 1 ;;
     {% if advance %}INC LR11 1 {% if k <= 2 %}; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% else %}ADD LR2 LR2 LR13{% endif %} ;;
{% endmacro %}

 {% for i in range(5) %}
 {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
 {% endfor %}
 {# Stage the input directly in its channel-major lane layout. #}
 {% if false %}
 SET LR1 CR0 ; SET LR8 CR0 ;;
 {{number('LR8',stage)}}
 {% for i in range(3) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
 input_direct:
 LD.MULT R0 LR1 {{cr.in0}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
 {{input_store(full)}}
 INC LR8 1 ; INC LR1 1 ;;
 BLT.S LR1 {{cr.M}} input_direct ;;
  {% elif true %}
 {# Gather the strided logical pixels from the packed storage. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {{number('LR8',stage)}}
 {% for i in range(3) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
 {{number('LR9',rows)}}
 {{number('LR10',channels)}}
 {{number('LR11',128)}}
 SET LR14 LR11 ;; DEC LR14 1 ;;
  {% set flat = false %}
 {% if not flat or rows//128 > 127 %}{{number('LR15',rows if not flat else rows//128)}}{% endif %}
 SET LR12 CR0 ;;
 input_pixel:
 {% if flat %}
 SET LR3 LR1 ; SET LR4 LR2 ; SET LR5 CR0 ;;
 {% else %}
 SET LR3 LR12 ; SET LR5 CR0 ;;
 {% endif %}
 DEC LR5 1 ; SET LR6 CR0 ;;
 input_channel:
 {% if not flat %}
  {# Decode the view's flat storage offset into the packed tensor coordinates. #}
  SET LR4 LR3 ; SET LR1 CR0 ; SET LR13 CR0 ;;
  {{number('LR7',in0_d1*in0_d2)}}
  decode_batch:
  BLT.S LR4 LR7 decode_pixel_setup ;;
  SUB LR4 LR4 LR7 ; INC LR13 1 ; B decode_batch ;;
  decode_pixel_setup:
  {{number('LR7',in0_d2*16)}}
  decode_pixel_block:
  BLT.S LR4 LR7 decode_pixel_remainder ;;
  SUB LR4 LR4 LR7 ; INC LR1 16 ; B decode_pixel_block ;;
  decode_pixel_remainder:
  {{number('LR7',in0_d2)}}
  decode_pixel:
  BLT.S LR4 LR7 decode_channel ;;
  SUB LR4 LR4 LR7 ; INC LR1 1 ; B decode_pixel ;;
  decode_channel:
  {# LR4=channel, LR1=pixel, LR13=batch. #}
  SET LR7 LR1 ; SET LR1 CR0 ;;
  {% set factor = ((in0_d1+63)//64)*((in0_d0*64+127)//128) %}
  {% for bit in range(factor.bit_length()-1,-1,-1) %}
  {% if not loop.first %}ADD LR1 LR1 LR1 ;;{% endif %}
  {% if (factor // 2**bit) % 2 %}ADD LR1 LR1 LR4 ;;{% endif %}
  {% endfor %}
  SET LR4 LR13 ;;
  {% for bit in range(in0_d0.bit_length()-1,-1,-1) %}
  {% if (in0_d0 // 2**bit) % 2 %}ADD LR4 LR4 LR7 ;;{% endif %}
  {% if not loop.last %}ADD LR4 LR4 LR4 ;; SUB LR4 LR4 LR13 ;;{% endif %}
  {% endfor %}
  lane_done:
  BLT.S LR4 LR11 decoded ;;
  DEC LR4 128 ; INC LR1 1 ; B lane_done ;;
  decoded:
 LD.MULT R0 LR1 {{cr.in0}} ;;
 {% else %}
 LD.MULT R0 LR3 {{cr.in0}} ;;
 {% endif %}
 MULT.EE LR4 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR5 {{cr.outtail}}.H ; INC LR5 1 ; INC LR6 1 ;;
 BEQ LR6 LR10 input_tail ;;
 {% if not flat %}
 ADD LR3 LR3 LR15 ;;
 {% else %}
 {% if rows//128 > 127 %}ADD LR3 LR3 LR15 ;;{% elif rows//128 %}INC LR3 {{rows//128}} ;;{% endif %}
 {% if rows % 128 %}
 INC LR4 {{rows%128}} ;;
 BLT.S LR4 LR11 input_chunk ;;
 DEC LR4 128 ; INC LR3 1 ;;
 {% endif %}
 {% endif %}
 input_chunk:
 {% if k > 1 %}
 BNE LR5 LR14 input_channel ;;
 {{input_store(full)}}
 INC LR8 1 ; DEC LR5 128 ;;
 {% endif %}
 B input_channel ;;
 input_tail:
 {{input_store(tail)}}
 INC LR8 1 ; INC LR2 1 ; INC LR12 1 ;;
 BLT.S LR2 LR11 input_next ;;
 SET LR2 CR0 ; INC LR1 1 ;;
 input_next:
 BLT.S LR12 LR9 input_pixel ;;
 {% endif %}
 {{number('LR13',k)}}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9 ;;
  INC LR14 {{stage}} ;;
row_loop:
{% if false %}
 {% if k <= 2 %}
 SET LR5 LR2 ; SET LR9 LR7 ;;
 {{inputptr()}}
 {{ scalar('ADD.FIRST','CR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR4 ;;
 {% for i in range(k) %}
 {% set ds = tail if loop.last else full %}
 MULT.RC.VE {{ 'LR4' if loop.first else 'LR15' }} CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR15{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;
 {% endfor %}
 {% elif k <= 8 %}
 {# Keep the first two input chunks resident across the mean reduction. #}
 SET LR5 LR2 ; SET LR9 LR7 ; ADD LR6 LR2 {{ step }} ;;
 {{inputptr()}}
 LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR4 ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ; DEC LR6 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ;;
 {% for i in range(2,k) %}
 {{ sum_chunk(tail if loop.last else full) }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% else %} ; INC LR5 1{% endif %} ;;
 {% endfor %}
 {% else %}
    SET LR5 LR2 ; SET LR9 LR7 ;;
  {{inputptr()}}
  ADD LR6 LR5 {{step}} ;;
 {{ scalar('ADD.FIRST','CR0') }} ; DEC LR6 1 ;;
 {{ sum_chunk(full,true) }} ;;
 INC LR5 1 ;;
sum_loop:
 BEQ LR5 LR6 sum_tail ;;
 {{ sum_chunk(full) }} ; INC LR5 1 ; B sum_loop ;;
sum_tail:
 {{ sum_chunk(tail) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
  {% endif %}
{% endif %}
  SET LR5 LR2 ; SET LR9 LR7 ;;
  {{inputptr()}}
  ADD LR6 LR5 {{step}} ;; DEC LR6 1 ;;
  {{scalar('ADD.FIRST','CR0')}} ;;
  {% macro sum_pair(ds) %}
  LD.MULT R0 LR5 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR0 {{ds}} ;;
  {% endmacro %}
  {% if k > 1 %}
  mean_chunks:
  {{sum_pair(full)}}
  INC LR5 1 ;; BLT.S LR5 LR6 mean_chunks ;;
  {% endif %}
  {{sum_pair(tail)}}
  {{ average() }}
 SET LR5 LR2 ;;
 {{inputptr()}}
 SET LR1 LR8 ;;
  {% if false %}
  {% if k <= 2 %}
  {{ encode('LR1',3) }}
   DEC LR1 1 ;; DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  {% for i in range(k) %}{{ center_cached(tail if loop.last else full,not loop.last,'LR4' if loop.first else 'LR15') }}{% endfor %}
 {% elif k <= 8 %}
   {{ encode('LR1',3) }}
   DEC LR1 1 ;; DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  {{ center_cached(full,true,'LR4') }}
  {{ center_cached(full,true,'LR15') }}
  INC LR9 1 ; INC LR5 2 ;;
  {% for i in range(2,k) %}
  {{ center(tail if loop.last else full,not loop.last) }}
  {% if not loop.last %}INC LR9 1 ;;{% endif %}
  {% endfor %}
 {% else %}
 {{ encode('LR1',3) }}
center_loop:
 BEQ LR5 LR6 center_tail ;;
 {{ center(full,true) }}
 INC LR9 1 ; B center_loop ;;
center_tail:
  {{ center(tail,false) }}
  {% endif %}
  {% endif %}
  {{ encode('LR1',3) }}
  {% if k > 1 and k <= 8 %}
  {% for i in range(k-1) %}
  {{center(full,true)}}
  INC LR9 1 ;;
  {% endfor %}
  {% elif k > 1 %}
  center_chunks:
  {{center(full,true)}}
  INC LR9 1 ; BLT.S LR5 LR6 center_chunks ;;
  {% endif %}
  {{center(tail,false)}}
  {% if false %}
  SET LR9 LR7 ; SET LR5 LR2 ; {{ scalar('ADD.FIRST','CR0') }}{% if k <= 2 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% if k <= 2 %}
  {% for i in range(k) %}{{ variance(loop.first,not loop.last) }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;{% endfor %}
  {% elif k <= 8 %}
  {% for i in range(k) %}{{ variance(loop.first) }} ;;{% endfor %}
  {% else %}
  {{ variance(true) }} ; INC LR5 1 ;;
variance_loop:
  {{ variance() }} ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop ;;
 {% endif %}
  {% if k > 2 %}LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;{% endif %}
  {% endif %}
  SET LR9 LR7 ; SET LR5 CR0 ;;
  {% if k > 1 %}
  {{variance(true)}} ; INC LR5 1 ;;
  {% if k > 2 %}
  variance_chunks:
   {{variance()}} ; INC LR5 1 ;;
   BLT.S LR5 LR13 variance_chunks ;;
  {% else %}
  {{variance()}} ;;
  {% endif %}
  {% else %}
  {{variance(true)}} ;;
  {% endif %}
  {{ average() }}
  LD.MULT R0 LR0 {{ cr.epsilon }} ; SET LR1 CR0 ;;
  {{ scalar() }} ; INC LR1 12 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
  INC LR5 12 ; INC LR6 9 ; INC LR7 14 ;;
  SET LR9 CR0 ; SET LR10 CR0 ;;
  INC LR9 16 ; INC LR10 18 ; SET LR1 LR6 ;;
  {{ encode('LR1',3) }}
  {{ newton(1) }} {{ newton(2) }}
  SET LR4 CR0 ;; INC LR4 128 ;; INC LR4 128 ;;
  SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR11 CR0 ; SET LR7 CR0 ;;
  INC LR7 32 ; SET LR8 CR0 ; SET LR12 CR0 ;;
  INC LR8 27 ; INC LR12 9 ; SET LR9 LR7 ;;
  {% if k <= 2 %}SET LR10 CR0{% else %}SET LR5 LR2{% endif %} ;;
  {% if k > 8 %}ADD LR6 LR2 {{ step }} ;; DEC LR6 1 ;;{% endif %}
  {% if k <= 2 %}LD.MULT R0 LR0 {{ cr.gamma }} ;;{% endif %}
 {% if k <= 2 %}
 {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
  {% elif k <= 8 %}
  {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last) }}{% endfor %}
  {% else %}
 affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }}
 {% endif %}
   BLT.S LR2 {{ cr.M }} row_loop ;;
   {% if false %}
   SET LR9 CR0 ; SET LR11 CR0 ;;
   {{number('LR12',out0_d1)}}
   {{number('LR13',out0_d0)}}
   {{number('LR14',k)}}
   {{number('LR15',out0_d1*k)}}
   output_row:
   {{number('LR8',stage)}}
   ADD LR8 LR8 LR11 ; SET LR6 CR0 ;;
   output_batch:
   SET LR7 CR0 ;;
   direct_out:
   LD.MULT R0 LR8 {{cr.tmp}} ;;
   MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; ADD LR1 LR8 {{cr.M}} ; LD.MULT R0 LR1 {{cr.tmp}} ;;
   {{scalar()}} ; ADD LR1 LR1 {{cr.M}} ; LD.MULT R0 LR1 {{cr.tmp}} ;;
   {{scalar()}} ; INC LR7 1 ;;
   BEQ LR7 LR14 output_tail ;;
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
   INC LR8 1 ; INC LR9 1 ; B direct_out ;;
   output_tail:
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
   INC LR9 1 ; INC LR6 1 ;;
   SUB LR8 LR8 LR14 ;;
   INC LR8 1 ;;
   ADD LR8 LR8 LR15 ;;
   BLT.S LR6 LR13 output_batch ;;
   ADD LR11 LR11 LR14 ; DEC LR12 1 ;;
   BLT.S CR0 LR12 output_row ;;
   HALT ;;
   {% endif %}
    B output_transpose ;;
    {% if false %}
   {# Gather each packed output row from the three residual planes. #}
   SET LR8 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
   {{number('LR14',stage)}}
   {{number('LR11',k)}}
   {{number('LR12',out0_d1)}}
   {{number('LR13',out0_d1*k)}}
   packed_batch:
   SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 LR14 ;; SET LR9 CR0 ;;
   {{number('LR10',out0_d2*((out0_d1+63)//64))}}
   packed_word:
   MULT.EE LR15 CR0 0 LR15 {{full}} {{q}} ; ACC.ADD.FIRST ;;
   {% macro gather_piece(piece, count) %}
   SET LR3 LR0 ; SET LR4 LR1 ; SET LR5 LR2 ;; SET LR6 CR0 ;; DEC LR6 1 ;;
   {% for i in range(piece) %}ADD LR5 LR5 {{cr.M}} ;;{% endfor %}
   {% if count != 1 %}{{number('LR7',count-2 if out0_d1 % 64 == 0 and count == 64 else count-1)}}{% endif %}
   LD.MULT R0 LR5 {{cr.tmp}} ;;
   gather_{{piece}}_{{count}}:
   {% if out0_d1 % 64 == 0 and count == 64 %}
   MULT.EE LR4 CR1 0 LR15 {{full}} {{q}} ; AGG.SUM LR6 {{cr.outtail}}.H ; INC LR6 1 ; ADD LR5 LR5 LR11 ; LD.MULT R0 LR5 {{cr.tmp}} ; BLT.S LR6 LR7 gather_{{piece}}_{{count}} ;;
   INC LR3 64 ;;
   BLT.S LR3 LR12 gather_next_{{piece}}_{{count}} ;;
   SET LR3 CR0 ; SUB LR5 LR5 LR13 ; INC LR4 1 ;;
   {% if k > 1 %}
   SET LR7 CR0 ;; INC LR7 128 ;;
   BLT.S LR4 LR7 gather_next_{{piece}}_{{count}} ;;
   SET LR4 CR0 ; INC LR5 1 ;;
   {% endif %}
   gather_next_{{piece}}_{{count}}:
   {% else %}
   MULT.EE LR4 CR1 0 LR15 {{full}} {{q}} ; AGG.SUM LR6 {{cr.outtail}}.H ; INC LR6 1 ; INC LR3 1 ; ADD LR5 LR5 LR11 ;;
   BLT.S LR3 LR12 gather_next_{{piece}}_{{count}} ;;
   SET LR3 CR0 ; SUB LR5 LR5 LR13 ; INC LR4 1 ;;
   {% if k > 1 %}
   SET LR7 CR0 ;; INC LR7 128 ;;
   BLT.S LR4 LR7 gather_reset_{{piece}}_{{count}} ;;
   SET LR4 CR0 ; INC LR5 1 ;;
   gather_reset_{{piece}}_{{count}}:
   {{number('LR7',count-1)}}
   {% endif %}
   gather_next_{{piece}}_{{count}}:
   {% if count != 1 %}LD.MULT R0 LR5 {{cr.tmp}} ; BLT.S LR6 LR7 gather_{{piece}}_{{count}} ;;{% endif %}
   {% endif %}
   {% if piece == 2 %}
   SET LR0 LR3 ; SET LR1 LR4 ; SET LR2 LR5 ;; SUB LR2 LR2 {{cr.M}} ;; SUB LR2 LR2 {{cr.M}} ;;
   {% endif %}
   {% endmacro %}
   {% set rem = (out0_d1-1)%64+1 %}
   {% if rem != 64 %}
   {{number('LR7',out0_d1 - rem)}}
   BEQ LR0 LR7 packed_tail ;;
   {% endif %}
   {% for p in range(3) %}{{gather_piece(p,64)}}{% endfor %}
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;; INC LR8 1 ; INC LR9 1 ;; BLT.S LR9 LR10 packed_word ;;
   {% if rem != 64 %}B packed_next_batch ;;
   packed_tail:
   {% for p in range(3) %}{{gather_piece(p,rem)}}{% endfor %}
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;; INC LR8 1 ; INC LR9 1 ;; BLT.S LR9 LR10 packed_word ;;
   {% endif %}
   packed_next_batch:
   ADD LR14 LR14 LR13 ;;
   {{number('LR7',stage+out0_d0*out0_d1*k)}}
   BLT.S LR14 LR7 packed_batch ;;
   HALT ;;
    {% endif %}
    {% if true %}
   output_transpose:
   SET LR8 CR0 ;;
   {{number('LR4',stage)}}
   {{number('LR12',k)}}
   {{number('LR14',out0_d0*out0_d2*((out0_d1+127)//128))}}
   batch_out:
   SET LR9 LR4 ; SET LR0 CR0 ; SET LR1 CR0 ;;
   SET LR15 CR0 ; SET LR13 CR0 ;;
   channel_out:
   SET LR11 LR9 ; SET LR5 CR0 ;;
   tile_out:
   {% set tiles = (out0_d1+127)//128 %}
   {% macro tile(tag,count,ds) %}
     {{number('LR10',count)}}
     {% for piece in [0,1,2] %}
     SET LR6 LR11 ; SET LR2 CR0 ; SET LR7 CR0 ;;
     {% for i in range(piece) %}ADD LR6 LR6 {{cr.M}} ;;{% endfor %}
     LD.MULT R0 LR6 {{cr.tmp}} ; DEC LR7 1 ; DEC LR10 3 ;;
     {% if count == 1 %}B last_{{tag}}_{{piece}} ;;{% endif %}
     gather_{{tag}}_{{piece}}:
     MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{cr.outtail}}.H ; INC LR7 1 ; INC LR6 {{k*out0_d0}} ; LD.MULT R0 LR6 {{cr.tmp}} ; BLT.S LR7 LR10 gather_{{tag}}_{{piece}} ;;
     last_{{tag}}_{{piece}}:
     MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{cr.outtail}}.H ; INC LR7 1 ; INC LR10 3{% if loop.last %} ; SET LR3 CR0{% endif %} ;;
     {% endfor %}
     INC LR3 3 ; LD.MULT R0 LR3 {{cr.epsilon}} ;;
     MULT.VE LR2 CR1 0 LR2 {{full}} {{q}} ; ACC.ADD ;;
     MULT.VE LR2 CR1 0 LR2 {{full}} {{q}} ; ACC.SUB ;;
     ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
     INC LR8 1 ; INC LR6 {{k*out0_d0}} ;;
     {% if tag == 'full' %}SET LR11 LR6 ;;
     SUB LR11 LR11 {{cr.M}} ;;
     SUB LR11 LR11 {{cr.M}} ;;{% endif %}
   {% endmacro %}
   {% if tiles > 1 %}
   {{number('LR7',tiles-1)}}
   BEQ LR5 LR7 tail_tile ;;
   {{tile('full',128,full)}}
   INC LR5 1 ; B tile_out ;;
   tail_tile:
   {% endif %}
   {{tile('tail',(out0_d1-1)%128+1,cr.outtail ~ '.L')}}
   INC LR15 1 ;;
   {{number('LR7',out0_d2)}}
   BEQ LR15 LR7 next_batch ;;
   INC LR0 1 ; INC LR13 1 ;;
   {{number('LR7',128)}}
   BLT.S LR13 LR7 channel_out ;;
   SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
   INC LR9 1 ;;
   B channel_out ;;
   next_batch:
   ADD LR4 LR4 LR12 ; BLT.S LR8 LR14 batch_out ;;
   HALT ;;
   {% endif %}
