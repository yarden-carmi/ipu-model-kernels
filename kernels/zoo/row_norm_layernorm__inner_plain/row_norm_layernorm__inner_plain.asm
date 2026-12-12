{% set out0_d2 = channels %}
{% set in0_d2 = channels %}
{% set q = cr.residual_formats ~ '.L' %}
{% set rq = cr.residual_formats ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = (channels + 127) // 128 %}
{% set exact_recip = 2**(channels.bit_length()-1) == channels %}
 {% set narrow = false %}
{% set direct_mean = narrow %}
{% set step = 'LR13' %}
{% set stage = 32 + 2*k + (1 if narrow else 0) %}
 {% set transpose_input = false %}
 {% macro inputptr() %}SET LR5 LR14 ;;{% endmacro %}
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
 {% if narrow and n == 1 %}
 {# Form x * (1.5 - v*x*x/2), splitting the correction only once. #}
 SET LR1 CR0 ;;
 INC LR1 1 ; LD.MULT R0 LR1 {{cr.epsilon}} ;;
 {{scalar('ADD.FIRST')}} ; SET LR1 LR9 ;;
 {{scalar('ADD',cr.half)}} ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{scalar('SUB',cr.half)}} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{scalar('SUB',cr.half)}} ; SET LR1 LR9 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
 {{mac('LR0','ADD.FIRST')}} ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{mac('LR0')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ;;
 {% else %}
 {{ product('LR5',n,'LR9',2,'LR10') }}
 SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(n) %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if not loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% else %} ; SET LR1 LR10 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
 {% endif %}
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
 {% if narrow and direct_mean %}
 {# Only lane zero contains the variance sum. Broadcast from the scaled ones row. #}
 LD.MULT R0 LR0 {{cr.tmp}} ; SET LR1 LR13 ; SET LR4 CR0 ;;
 {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR1 ; INC LR4 3 ; LD.MULT.CYCLIC LR4 {{cr.epsilon}} LR0 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR1 ; LD.MULT R1 LR0 {{cr.tmp}} ;;
 MULT.RC.VE LR0 LR3 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; DEC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
 {% else %}
 {% if not staged %}{{ encode('LR0',1) }}{% endif %}
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR0 ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR4 CR0 ;;
  {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR4 3 ; LD.MULT.CYCLIC LR4 {{ cr.epsilon }} LR0 ;;
 {# The folded reciprocal has no residual pieces for powers of two. #}
 {% for i in range(1 if exact_recip else 3) %}
  SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for j in range(3) %}
  MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif i < (0 if exact_recip else 2) %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.epsilon }} LR0{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% endif %}
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}
{% endmacro %}
 {% macro center(ds,advance) %}
  LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR1 LR8 ;;
  {{ scalar('ADD.FIRST',fmt=iq) }}{% if advance %} ; INC LR5 1{% endif %} ;;
  MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 2 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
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
  MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1{% if narrow and direct_mean %} ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR0{% endif %}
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
     {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }}{% if loop.first %} ; LD.MULT R1 LR9 {{ cr.tmp }}{% endif %} ;;
   {{ mac('LR4') }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR3 ;;
   {{ mac('LR3','ADD.FIRST','R1') }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
   {{ mac('LR3') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
   {% if narrow %}{{ mac('LR3') }} ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
   {{ mac('LR3') }} ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
   {{ mac('LR0') }} ; DEC LR9 1 ;;
   {% endif %}
   {{ mac('LR3',src='R1') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
  {% for i in range(3) %}
          {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.beta }}{% else %} ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ ds }} {{cr.qf_out0}}.L {{ cr.out0 }} LR14{% endif %} ;;
   {% endfor %}
    {% if false %}
       LD.MULT R0 LR14 {{cr.tmp}} ; ADD LR10 LR14 {{cr.M}} ;;
       {{scalar('SUB',fmt=cr.qf_out0 ~ '.L')}} ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR10 ;;
       {% endif %}
       {% if false %}
       LD.MULT R0 LR14 {{cr.tmp}} ;;
       {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
       {% endif %}
        INC LR14 1 ; {% if advance %}INC LR11 1 {% if k <= 2 %}; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% else %}INC LR2 1{% endif %} ;;
{% endmacro %}

 {% for i in range(5) %}
 {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
 {% endfor %}
  {% if false %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
 {{number('LR8',stage)}}
 {% for i in range(3) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
 input_direct:
 LD.MULT R0 LR1 {{cr.in0}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
 {{input_store(full)}}
 INC LR8 1 ; INC LR1 1 ;;
 BLT.S LR1 {{cr.M}} input_direct ;;
  {% elif false %}
 {# The view is column-major over the stored contiguous logical tensor. #}
 SET LR8 CR0 ;; {{number('LR8',stage)}}
 {% for i in range(3) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
 SET LR12 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
  {{number('LR9',rows)}} {{number('LR10',channels)}}
  SET LR14 LR10 ;; DEC LR14 1 ;;
 {{number('LR11',128)}}
  gather_row:
  {# Decode the logical row [d0,d1] to the view's storage offset. #}
  SET LR7 LR12 ; SET LR4 CR0 ;;
  {{number('LR15',in0_d1)}}
  gather_row_decode:
  BLT.S LR7 LR15 gather_row_decoded ;;
  SUB LR7 LR7 LR15 ; INC LR4 1 ; B gather_row_decode ;;
  gather_row_decoded:
  {{number('LR15',in0_d0)}}
  gather_row_scale:
  BEQ LR7 CR0 gather_row_scaled ;;
  ADD LR4 LR4 LR15 ; DEC LR7 1 ; B gather_row_scale ;;
  gather_row_scaled:
  SET LR3 CR0 ;;
  gather_row_physical:
  BLT.S LR4 LR10 gather_row_ready ;;
  SUB LR4 LR4 LR10 ; INC LR3 {{k}} ; B gather_row_physical ;;
  gather_row_ready:
  SET LR5 CR0 ; SET LR6 CR0 ;; DEC LR5 1 ;;
 SET LR1 LR3 ; SET LR2 LR4 ;;
 gather_channel:
  SET LR7 LR1 ; SET LR13 LR2 ;;
  {% if k <= 32 %}
  {% for i in range(k - 1) %}
  BLT.S LR13 LR11 gather_load ;;
  DEC LR13 128 ; INC LR7 1 ;;
  {% endfor %}
  {% else %}
  gather_lane:
  BLT.S LR13 LR11 gather_load ;;
  DEC LR13 128 ; INC LR7 1 ; B gather_lane ;;
  {% endif %}
  gather_load:
 LD.MULT R0 LR7 {{cr.in0}} ; INC LR6 1 ;;
  MULT.EE LR13 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR5 {{cr.outtail}}.H ; INC LR5 1 ; ADD LR2 LR2 LR9 ; SET LR7 LR11 ; BEQ LR6 LR10 gather_tail ;;
  {% if (rows + channels - 1) // channels <= 32 %}
  {% for i in range((rows + channels - 1) // channels) %}
  BLT.S LR2 LR10 gather_decoded ;;
  SUB LR2 LR2 LR10 ; INC LR1 {{k}} ;;
  {% endfor %}
  {% else %}
  gather_decode:
  BLT.S LR2 LR10 gather_decoded ;;
  SUB LR2 LR2 LR10 ; INC LR1 {{k}} ; B gather_decode ;;
  {% endif %}
  gather_decoded:
 {% if k > 1 %}
  DEC LR7 1 ;;
 BLT.S LR5 LR7 gather_channel ;;
 {{input_store(full)}}
 INC LR8 1 ; SET LR5 CR0 ;; DEC LR5 1 ;;
 {% endif %}
 B gather_channel ;;
 gather_tail:
 {{input_store(tail)}}
  INC LR8 1 ; INC LR12 1 ;;
 BLT.S LR12 LR9 gather_row ;;
  {% elif false %}
  {# Gather the strided logical pixels from the packed storage. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {{number('LR8',stage)}}
 {% for i in range(3) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
 {{number('LR9',rows)}}
 {{number('LR10',channels)}}
 {{number('LR11',128)}}
 SET LR14 LR11 ;; DEC LR14 1 ;;
 {% set flat = in0_d1 % 16 == 0 and in0_d2 % 8 == 0 %}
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
 {# Decode a flat view offset through the padded physical pack groups. #}
 SET LR4 LR3 ; SET LR1 CR0 ;;
 {{number('LR7',in0_d1*in0_d2)}}
 {{number('LR13',((in0_d1+15)//16)*((16*in0_d2+127)//128))}}
 decode_batch:
 BLT.S LR4 LR7 decode_group_setup ;;
 SUB LR4 LR4 LR7 ; ADD LR1 LR1 LR13 ; B decode_batch ;;
 decode_group_setup:
 {{number('LR7',16*in0_d2)}}
 {{number('LR13',(16*in0_d2+127)//128)}}
 decode_group:
 BLT.S LR4 LR7 decode_row ;;
 SUB LR4 LR4 LR7 ; ADD LR1 LR1 LR13 ; B decode_group ;;
 decode_row:
 BLT.S LR4 LR11 decoded ;;
 DEC LR4 128 ; INC LR1 1 ; B decode_row ;;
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
   {% if false %}
  {{number('LR8',stage)}} {% for i in range(4) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
  SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
  SET LR0 CR0 ; DEC LR6 1 ;;
  {{number('LR10',in0_d1-1)}} {{number('LR11',channels)}} {{number('LR12',128)}}
  input_transpose:
  LD.MULT R0 LR5 {{cr.in0}} ;;
  MULT.EE LR10 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR6 {{cr.half}}.H ; INC LR5 1 ; INC LR6 1 ; INC LR7 1 ;;
  BEQ LR7 LR11 input_transpose_tail ;;
  BLT.S LR7 LR12 input_transpose ;;
  ACTIVATE.QUANTIZE identity {{full}} {{iq}} {{cr.tmp}} LR8 ;;
  INC LR8 1 ; SET LR6 CR0 ; INC LR12 128 ;; DEC LR6 1 ; B input_transpose ;;
  input_transpose_tail:
  ACTIVATE.QUANTIZE identity {{tail}} {{iq}} {{cr.tmp}} LR8 ;;
  {% endif %}
  {{number('LR13',k)}}
  SET LR0 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
  INC LR3 128 ; SET LR8 CR0 ; SET LR7 CR0 ;;
  INC LR8 27 ; INC LR7 32 ;;
   {# LR14 is the direct output row pointer. #}
 {% if direct_mean %}
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.epsilon}} LR15 ;;
 {% endif %}
row_loop:
 {% if transpose_input %}
 {# Decode the token into a batch offset and the two slots of its packed channel pair. #}
 {% set pitch = (2 * in0_d1 + 127) // 128 %}
 {{number('LR10',in0_d1)}} {{number('LR11',pitch)}}
 SET LR5 LR2 ; SET LR6 CR0 ;;
 {% if in0_d0 > 1 %}
 {{number('LR15',pitch*((in0_d2+1)//2))}}
 packed_batch_decode:
 BLT.S LR5 LR10 packed_batch_ready ;;
 SUB LR5 LR5 LR10 ; ADD LR6 LR6 LR15 ; B packed_batch_decode ;;
 packed_batch_ready:
 {% endif %}
 ADD LR10 LR5 LR10 ; SET LR1 LR6 ;;
 packed_lane0:
 BLT.S LR5 LR3 packed_lane1 ;;
 DEC LR5 128 ; INC LR1 1 ; B packed_lane0 ;;
 packed_lane1:
 BLT.S LR10 LR3 packed_lane_ready ;;
 DEC LR10 128 ; INC LR6 1 ; B packed_lane1 ;;
 packed_lane_ready:
 INC LR10 128 ; SET LR4 CR0 ;;
 INC LR4 100 ;;
 {% macro packed_word_pair(prefetch, branch='') %}
 MULT.EE LR5 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR9 {{cr.outtail}}.L ; INC LR9 1 ; ADD LR1 LR1 LR11 ; LD.MULT R1 LR6 {{cr.in0}} ;;
 MULT.EE LR10 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR9 {{cr.outtail}}.L ; INC LR9 1 ; ADD LR6 LR6 LR11{% if prefetch %} ; LD.MULT R0 LR1 {{cr.in0}}{% endif %}{% if branch %} ; BLT.S LR9 LR12 {{branch}}{% endif %} ;;
 {% endmacro %}
 {% macro packed_pair(label,count,following,limit_ready=false) %}
 {% set pipelined = count if following else count-2 %}
 {% if pipelined > 0 %}
 {% if pipelined > 2 and not limit_ready %}{{number('LR12',pipelined-3)}}{% endif %}
 {{label}}:
 {{packed_word_pair(true,label if pipelined > 2 else '')}}
 {% endif %}
 {% if not following and count > 0 %}{{packed_word_pair(false)}}{% endif %}
 {% endmacro %}
 {% macro packed_store(ds) %}
 {{ encode('LR4',1,ds) }}
 LD.MULT R0 LR4 {{cr.tmp}} ; ADD LR9 LR4 LR13 ;;
 {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR9 ;;
 {% endmacro %}
 {% if k > 1 %}
 {{number('LR15',100+k-1)}}
 {{number('LR12',123)}}
 packed_chunk:
 SET LR9 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
 DEC LR9 1 ;;
 {{packed_pair('packed_full_pair',128,false,true)}}
 {{packed_store(full)}}
 INC LR4 1 ;;
 BLT.S LR4 LR15 packed_chunk ;;
 {% endif %}
 {% set n = (channels-1)%128+1 %}
 SET LR9 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
 DEC LR9 1 ;;
 {{packed_pair('packed_tail_pair',n//2*2,n%2 != 0)}}
 {% if n % 2 %}
 MULT.EE LR5 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR9 {{cr.outtail}}.L ; INC LR9 1 ;;
 {% endif %}
 {{packed_store(tail)}}
  SET LR4 LR3 ; SET LR12 CR0 ;; INC LR4 128 ; INC LR12 9 ;;
 {% endif %}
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
    {% macro sum_input(first,last) %}
     MULT.VE LR0 CR1 0 LR0 {{tail if last else full}} {{iq}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{tail if last else full}}{% if not last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.in0}}{% endif %} ;;
   {% endmacro %}
    {% if direct_mean %}
     SET LR9 LR7 ; SET LR1 CR0 ; SET LR5 LR2 ;; {{inputptr()}} LD.MULT.CYCLIC LR5 {{cr.tmp if transpose_input else cr.in0}} LR4 ;;
    MULT.RC.VE LR4 {{cr.inv_channels}} 0 LR0 {{tail}} {{iq}} ; AGG.SUM.FIRST LR0 {{tail}} ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR1 ;;
    {% else %}
     SET LR5 LR14 ; SET LR9 LR7 ; LD.MULT R0 LR5 {{cr.in0}} ;;
    {% if k <= 8 %}
   {% for i in range(k) %}{{sum_input(loop.first,loop.last)}}{% endfor %}
   {% else %}
     ADD LR6 LR5 LR13 ;; DEC LR6 1 ;;
    {{sum_input(true,false)}}
    mean_more:
    {{sum_input(false,false)}}
    BLT.S LR5 LR6 mean_more ;;
   {{sum_input(false,true)}}
   {% endif %}
   {{ average() }}
    SET LR1 LR8 ; SET LR5 LR2 ;; {{inputptr()}}
   {% endif %}
  {% if false %}
  {% if k <= 2 %}
  {{ encode('LR1',3) }}
   DEC LR1 1 ;; DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  {% for i in range(k) %}{{ center_cached(tail if loop.last else full,not loop.last,'LR4' if loop.first else 'LR15') }}{% endfor %}
 {% elif k <= 8 %}
   {% if not direct_mean %}{{ encode('LR1',3) }}{% endif %}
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
   {% if not (k == 1 and exact_recip) %}{{ encode('LR1',3) }}{% endif %}
   SET LR1 LR8 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
   INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;;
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
   {% if direct_mean %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR1 ;;
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR1 ;;
   MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; SET LR1 CR0 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
   {% for i in range(3) %}
   MULT.RC.VE LR15 LR0 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}}{% else %} ; ACTIVATE.QUANTIZE identity {{tail}} {{q}} {{cr.tmp}} LR9{% endif %} ;;
   {% endfor %}
   LD.MULT R0 LR9 {{cr.tmp}} ;;
    {{scalar('SUB')}} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{tail}} {{q}} {{cr.tmp}} LR9 ;;
    LD.MULT R0 LR9 {{cr.tmp}} ;;
    {{scalar('SUB')}} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{tail}} {{q}} {{cr.tmp}} LR9 ;;
   {% else %}
   {{center(tail,false)}}
   {% endif %}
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
   SET LR9 LR7{% if k > 8 %} ; SET LR5 CR0{% endif %} ;;
  {% if k > 1 %}
    {{variance(true)}}{% if k > 8 %} ; INC LR5 1{% endif %} ;;
   {% if k <= 8 %}
   {% for i in range(1,k) %}{{variance()}} ;;{% endfor %}
   {% else %}
   variance_chunks:
    {{variance()}} ; INC LR5 1 ;;
    BLT.S LR5 LR13 variance_chunks ;;
  {% endif %}
  {% else %}
  {{variance(true)}} ;;
  {% endif %}
  {{ average() }}
   LD.MULT R0 LR0 {{ cr.epsilon }} ; SET LR5 CR0 ; SET LR6 CR0 ;;
   {{ scalar() }} ; INC LR5 12 ; INC LR6 9 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
   SET LR7 CR0 ;;
   INC LR7 14 ;;
  SET LR9 CR0 ; SET LR10 CR0 ;;
  INC LR9 16 ; INC LR10 18 ; SET LR1 LR6 ;;
  {{ encode('LR1',3) }}
   {# The 128-channel path uses one Newton correction of the LUT seed.
      The affine multiply still consumes both FP8 pieces of the result. #}
   {{ newton(1) }}
   {% if channels != 128 %}{{ newton(2) }}{% endif %}
   SET LR1 LR5 ; ADD LR4 LR3 LR3 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
   INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR11 CR0 ; SET LR7 CR0 ;;
   {% if narrow %}
   INC LR7 32 ; SET LR12 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR0 {{ cr.gamma }} ;;
   INC LR12 9 ; SET LR9 LR7 ;;
   {% else %}
  INC LR7 32 ; SET LR8 CR0 ; SET LR12 CR0 ;;
  INC LR8 27 ; INC LR12 9 ; SET LR9 LR7 ;;
   {% if k > 8 %}SET LR5 CR0 ; SET LR6 LR13 ;; DEC LR6 1 ;;{% endif %}
   {% if k <= 2 %}LD.MULT R0 LR0 {{ cr.gamma }} ;;{% endif %}
   {% endif %}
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
       BLT.S LR14 {{ cr.M }} row_loop ;;
       HALT ;;
       {% if false %}
      {% if false %}
      SET LR8 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ;;
      {{number('LR5',stage)}} {{number('LR12',out0_d0*out0_d2)}} {{number('LR13',128)}}
      DEC LR0 1 ; DEC LR13 1 ; INC LR3 127 ;;
      LD.MULT R0 LR5 {{cr.tmp}} ; ADD LR4 LR5 {{cr.M}} ;;
      LD.MULT R1 LR4 {{cr.tmp}} ;;
      scatter_output:
      MULT.EE LR0 CR1 0 LR2 {{full}} {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR2 {{cr.half}}.H ; INC LR0 1 ; INC LR3 1 ;;
      MULT.EE LR3 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR2 {{cr.half}}.H ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ; DEC LR12 1 ;;
      INC LR8 1 ; BEQ LR12 CR0 scatter_done ;;
     BLT.S LR0 LR13 scatter_output ;;
      SET LR0 CR0 ; SET LR3 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ;; DEC LR0 1 ; INC LR3 127 ; ADD LR4 LR5 {{cr.M}} ;; LD.MULT R1 LR4 {{cr.tmp}} ; B scatter_output ;;
     scatter_done:
     {% endif %}
       {% endif %}
      {# The two channels of a pack are concatenated before the final row padding. #}
      {% set tokens = out0_d1 %}
      {% set rem = tokens % 128 %}
      {% macro gather_segment(tag,n,lane) %}
      {% if n %}
      {{number('LR7',lane)}} DEC LR7 1 ; LD.MULT R0 LR11 {{cr.tmp}} ;;
      {% if n <= 4 %}
      {% for i in range(n) %}
      MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; INC LR11 {{k}}{% if not loop.last %} ; LD.MULT R0 LR11 {{cr.tmp}}{% endif %} ;;
      {% endfor %}
      {% else %}
      {{number('LR10',lane+n-3)}}
      gather_{{tag}}:
      MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; INC LR11 {{k}} ; LD.MULT R0 LR11 {{cr.tmp}} ; BLT.S LR7 LR10 gather_{{tag}} ;;
      MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; INC LR11 {{k}} ;;
      {% endif %}
      {% endif %}
      {% endmacro %}
      {% macro gather_store(ds) %}
      ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
      INC LR8 1 ;;
      {% endmacro %}
      {% macro prefix(tag) %}
      SET LR11 LR9 ;;
      {% if tokens >= 128 %}
      {{number('LR5',tokens//128)}}
      prefix_{{tag}}:
      {{gather_segment(tag ~ '_first',128,0)}}
      {{gather_store(full)}}
      DEC LR5 1 ;;
      BNE LR5 CR0 prefix_{{tag}} ;;
      {% endif %}
      {{gather_segment(tag ~ '_boundary',rem,0)}}
      {% endmacro %}
      SET LR8 CR0 ; SET LR12 CR0 ; SET LR2 CR0 ;;
      {{number('LR4',stage)}} {{number('LR13',128)}} {{number('LR14',out0_d0)}}
      transpose_batch:
      SET LR9 LR4 ; SET LR0 CR0 ;;
      {% if out0_d2 >= 2 %}
      {{number('LR15',out0_d2//2)}}
      transpose_pair:
      {{prefix('pair')}}
      INC LR0 1 ; SET LR11 LR9 ;;
      {% if rem %}
      {{gather_segment('cross',[tokens,128-rem]|min,rem)}}
      {{gather_store(cr.pack_tail ~ '.L' if tokens+rem < 128 else full)}}
      {% endif %}
      {% set remaining = tokens - ([tokens,128-rem]|min if rem else 0) %}
      {% if remaining >= 128 %}
      {{number('LR5',remaining//128)}}
      suffix_pair:
      {{gather_segment('second',128,0)}}
      {{gather_store(full)}}
      DEC LR5 1 ;;
      BNE LR5 CR0 suffix_pair ;;
      {% endif %}
      {% if remaining % 128 %}
      {{gather_segment('last',remaining%128,0)}}
      {{gather_store(cr.pack_tail ~ '.L')}}
      {% endif %}
      INC LR0 1 ; DEC LR15 1 ;;
      BLT.S LR0 LR13 transpose_pair_next ;;
      SET LR0 CR0 ; INC LR9 1 ;;
      transpose_pair_next:
      BNE LR15 CR0 transpose_pair ;;
      {% endif %}
      {% if out0_d2 % 2 %}
      {{prefix('single')}}
      {% if rem %}{{gather_store(cr.pack_tail ~ '.H')}}{% endif %}
      {% if (2*tokens+127)//128 > (tokens+127)//128 %}
      {{number('LR5',(2*tokens+127)//128-(tokens+127)//128)}}
      zero_pair:
      {{scalar('ADD.FIRST','CR0')}} ;;
      {{gather_store(full)}}
      DEC LR5 1 ;;
      BNE LR5 CR0 zero_pair ;;
      {% endif %}
      {% endif %}
      {{number('LR10',tokens*k)}}
      ADD LR4 LR4 LR10 ; INC LR12 1 ;;
      BLT.S LR12 LR14 transpose_batch ;;
      HALT ;;
      {% if false %}
      {% if false %}
      {# Transpose 16 tokens by eight channels into microtiles, then join
        the eight-token halves into the packed output rows. #}
     {{number('LR12',0x03020100)}} {{number('LR13',0x07060504)}}
     {{number('LR14',0x30201000)}} {{number('LR15',0x70605040)}}
     {{number('LR11',stage)}}
     ADD LR10 LR11 {{cr.M}} ; SET LR9 CR0 ; SET LR7 LR11 ;;
     SET LR8 LR10 ;;
     SET LR6 CR0 ;; INC LR6 {{k}} ;;
     microtile:
     SET LR0 LR12 ; SET LR1 LR13 ; SET LR5 CR0 ;;
     INC LR5 {{channels//8}} ;;
     microtile_slice:
     SET LR2 LR14 ; SET LR3 LR15 ; SET LR4 LR7 ; LD.MULT R0 LR4 {{cr.tmp}} ;;
     SET LR11 LR4 ;; INC LR11 {{14*k}} ;;
     MULT.VE LR9 CR1 0 LR9 {{full}} {{rq}} ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR4 {{k}} ; LD.MULT R0 LR4 {{cr.tmp}} ;;
     microtile_token:
     MULT.VE LR9 CR1 0 LR9 {{full}} {{rq}} ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR4 {{k}} ; ADDBI LRD2 1 ; LD.MULT R0 LR4 {{cr.tmp}} ; BLT.S LR4 LR11 microtile_token ;;
     MULT.VE LR9 CR1 0 LR9 {{full}} {{rq}} ; ACC.RESHAPE LRD0 LRD2 0 ; ACTIVATE.QUANTIZE identity {{full}} {{rq}} {{cr.tmp}} LR8 ; ADDBI LRD2 1 ; DEC LR5 1 ;;
     ADDBI LRD0 8 ; INC LR8 1 ; BNE LR5 CR0 microtile_slice ;;
     INC LR7 1 ; DEC LR6 1 ;;
     BNE LR6 CR0 microtile ;;
     INC LR6 {{k}} ; INC LR7 {{15*k}} ;;
     BLT.S LR7 LR10 microtile ;;
     SET LR7 LR10 ; SET LR8 CR0 ;; 
     {{number('LR6',channels//8)}}
     ADD LR9 LR7 LR6 ;;
     output_group:
     SET LR14 LR12 ; SET LR15 LR13 ; SET LR5 CR0 ;;
     INC LR5 8 ;;
     output_channel:
     SET LR4 LR7 ;;
     {% macro join_tile(n,ds) %}
     SET LR2 LR12 ; SET LR3 LR13 ; SET LR0 LR14 ;;
     SET LR1 LR15 ; SET LR9 CR0 ; LD.MULT R0 LR4 {{cr.tmp}} ;;
     {% for i in range(n//2) %}
     MULT.VE LR9 CR1 0 LR9 {{full}} {{rq}} ; ACC.RESHAPE LRD0 LRD2 0{% if not loop.first %} ; ADDBI LRD0 -8 ; ADDBI LRD2 8{% endif %} ;;
     MULT.VE LR9 CR1 0 LR9 {{full}} {{rq}} ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD0 8 ; ADDBI LRD2 8 ; ADD LR4 LR4 LR6{% if not loop.last %} ; LD.MULT R0 LR4 {{cr.tmp}}{% else %} ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8{% endif %} ;;
     {% endfor %}
     INC LR8 1 ;;
     {% endmacro %}
     {% if out0_d1 >= 128 %}
     {{number('LR11',out0_d1//128)}}
     output_tile:
     {{join_tile(16,full)}}
     {# The branch tests the counter before the same-word decrement. #}
     DEC LR11 1 ; BNE LR11 CR1 output_tile ;;
     {% endif %}
     {% if out0_d1 % 128 %}
     {{join_tile((out0_d1 % 128)//8,cr.outtail ~ '.L')}}
     {% endif %}
     ADDBI LRD14 16 ; DEC LR5 1 ;;
     BNE LR5 CR0 output_channel ;;
     INC LR7 1 ;;
     {{number('LR9',stage)}} ADD LR9 LR9 {{cr.M}} ;; ADD LR9 LR9 LR6 ;;
     BLT.S LR7 LR9 output_group ;;
     HALT ;;
      {% elif false %}
       {# Walk each output channel in token order. The e4 staging row keeps
          small values without a second residual plane or transpose pass. #}
    {% set tiles = (out0_d1+127)//128 %}
    {% macro gather(tag,n,ds) %}
     {% for p in [0] %}
    SET LR6 LR11 ; SET LR7 CR0 ;;
    {% for i in range(p) %}ADD LR6 LR6 {{cr.M}} ;;{% endfor %}
    DEC LR7 1 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    {% if n > 1 %}
    gather_{{tag}}_{{p}}:
      MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{cr.half}}.H ; INC LR7 1 ; INC LR6 {{k}} ; LD.MULT R0 LR6 {{cr.tmp}} ; BLT.S LR7 LR10 gather_{{tag}}_{{p}} ;;
    {% endif %}
      MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{cr.half}}.H ; INC LR7 1 ; INC LR6 {{k}}{% if loop.last %} ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8{% endif %} ;;
    {% endfor %}
    SET LR11 LR6 ; INC LR8 1 ;;
    {% endmacro %}
    SET LR8 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
    {{number('LR4',stage)}} {{number('LR12',out0_d2)}} {{number('LR13',128)}}
    channel_out:
    SET LR11 LR4 ;;
    {% if tiles > 1 %}
    {{number('LR14',tiles-1)}} SET LR10 LR13 ;; DEC LR10 3 ;;
    tile_out:
    {{gather('full',128,full)}}
    DEC LR14 1 ;; BNE LR14 CR0 tile_out ;;
    {% endif %}
    {{number('LR10',(out0_d1-1)%128+1)}} DEC LR10 3 ;;
    {{gather('tail',(out0_d1-1)%128+1,cr.outtail ~ '.L')}}
    DEC LR12 1 ;; BEQ LR12 CR0 output_done ;;
    INC LR0 1 ;; BLT.S LR0 LR13 channel_out ;;
    SET LR0 CR0 ; INC LR4 1 ; B channel_out ;;
    output_done:
    HALT ;;
     {% endif %}
     {% if out0_d1 >= 64 %}
    {# Results are staged in logical [d0,d1,channel] order; output rows
      interchange d0 and d1 without changing the lane dimension. #}
   SET LR8 CR0 ; {{number('LR4',stage)}}
   {{number('LR12',out0_d0)}} {{number('LR14',out0_d1)}}
   SET LR15 CR0 ;;
   output_dim1:
   SET LR13 CR0 ; SET LR9 LR4 ;;
   output_dim0:
   SET LR11 LR9 ; SET LR5 CR0 ;;
   output_chunk:
   ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
   {{scalar('ADD.FIRST')}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
   ADD LR6 LR6 {{cr.M}} ; {{scalar('ADD')}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
   {{scalar('ADD')}} ;;
   {% if k > 1 %}
   INC LR5 1 ;;
   {{number('LR7',k)}}
   BEQ LR5 LR7 output_tail ;;
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
   INC LR8 1 ; INC LR11 1 ; B output_chunk ;;
   output_tail:
   {% endif %}
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
   INC LR8 1 ;;
   {{number('LR7',out0_d1*k)}}
    ADD LR9 LR9 LR7 ; INC LR13 1 ;;
    BLT.S LR13 LR12 output_dim0 ;;
    INC LR4 {{k}} ; INC LR15 1 ;;
    BLT.S LR15 LR14 output_dim1 ;;
   HALT ;;
      {% elif false %}
    {# Two 32-token channels share a row; lanes 64..127 are padding. #}
    SET LR8 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
    {{number('LR4',stage)}} {{number('LR12',out0_d2)}} {{number('LR13',128)}}
    pair_channel:
    {% for channel in range(2) %}
    SET LR7 CR0 ; SET LR11 LR4 ;; DEC LR7 1 ;;
    {% if channel %}INC LR7 {{out0_d1}} ;;{% endif %}
    {{number('LR10',(channel+1)*out0_d1-2)}}
    ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
    pair_gather_{{channel}}:
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; INC LR11 {{k}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR7 {{cr.half}}.H ; INC LR6 {{k}} ; LD.MULT R0 LR11 {{cr.tmp}} ; BLT.S LR7 LR10 pair_gather_{{channel}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR7 {{cr.half}}.H ;;
    INC LR0 1 ; DEC LR12 1 ;;
    BLT.S LR0 LR13 pair_lane_ok_{{channel}} ;;
    SET LR0 CR0 ; INC LR4 1 ;;
    pair_lane_ok_{{channel}}:
    {% endfor %}
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
    BNE LR12 CR0 pair_channel ;;
    HALT ;;
   SET LR8 CR0 ;;
   {{number('LR4',stage)}}
   {{number('LR14',out0_d0)}}
   SET LR12 CR0 ; SET LR2 CR0 ;;
   packed_batch:
   SET LR15 CR0 ; SET LR9 LR4 ; SET LR0 CR0 ;;
   packed_group:
    SET LR11 LR9 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
     {{number('LR13',out0_d1)}}
    {{number('LR10',63)}}
   packed_element:
   ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
     MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR7 {{cr.half}}.H ; DEC LR13 1 ; INC LR11 {{k}} ;;
    BEQ LR13 CR0 packed_last ;;
   BLT.S LR7 LR10 packed_element ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR7 CR0 ;;
    INC LR8 1 ;;
   DEC LR7 1 ; B packed_element ;;
    packed_last:
     ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
     INC LR8 1 ; INC LR15 1 ; INC LR0 1 ;;
    {{number('LR10',128)}}
    BLT.S LR0 LR10 packed_lane_ok ;;
    SET LR0 CR0 ; INC LR9 1 ;;
    packed_lane_ok:
   {{number('LR10',out0_d2)}}
   BLT.S LR15 LR10 packed_group ;;
   {{number('LR10',out0_d1*k)}}
    ADD LR4 LR4 LR10 ; INC LR12 1 ;;
    BLT.S LR12 LR14 packed_batch ;;
   HALT ;;
   {% if false %}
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
     {% for piece in [2,1,0] %}
     SET LR6 LR11 ; SET LR2 CR0 ; SET LR7 CR0 ;;
     {% for i in range(piece) %}ADD LR6 LR6 {{cr.M}} ;;{% endfor %}
     LD.MULT R0 LR6 {{cr.tmp}} ; DEC LR7 1 ; DEC LR10 3 ;;
     {% if count == 1 %}B last_{{tag}}_{{piece}} ;;{% endif %}
     gather_{{tag}}_{{piece}}:
     MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{cr.outtail}}.H ; INC LR7 1 ; INC LR6 {{k}} ; LD.MULT R0 LR6 {{cr.tmp}} ; BLT.S LR7 LR10 gather_{{tag}}_{{piece}} ;;
     last_{{tag}}_{{piece}}:
     MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{cr.outtail}}.H ; INC LR7 1 ; INC LR10 3 ;;
     {% endfor %}
     ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
     INC LR8 1 ; INC LR6 {{k}} ;;
     SET LR11 LR6 ;;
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
   {{number('LR7',out0_d1*k)}}
   ADD LR4 LR4 LR7 ; BLT.S LR8 LR14 batch_out ;;
     HALT ;;
    {% endif %}
    {% endif %}
    {% endif %}
