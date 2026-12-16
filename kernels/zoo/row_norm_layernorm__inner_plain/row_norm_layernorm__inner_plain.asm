{% set q = cr.residual_formats ~ '.L' %}
{% set rq = cr.residual_formats ~ '.H' %}
{% set source_q = cr.qf_in0 ~ '.L' %}
{% set iq = source_q %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = (channels + 127) // 128 %}
{# Store normalized chunks directly in the consumer's channel-lane layout. #}
{% set direct_output = false %}
{% set aligned_output = channels % 128 == 0 %}
{% set unroll = 4 %}
{% set padded_input = (in0_d1*in0_d2) % 128 and in0_d0 > 1 %}
{% set fused_row_tail = false %}
{% set exact_recip = 2**(channels.bit_length()-1) == channels %}
{% set narrow = false %}
{% set direct_mean = false %}
{% set step = 'LR13' %}
{% set input_stage = 32 + 3*k %}
{% set stage = 32 + 5*k %}
{% macro inputptr() %}
 {{number('LR5',input_stage)}}
{% endmacro %}
{% macro emit_packed64() %}
    {{number('LR11',stage)}} {{number('LR13',128)}}
    {{number('LR14',channels)}} SET LR8 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
    packed64_channel:
    SET LR12 LR11 ; {{number('LR15',(rows+63)//64)}}
    packed64_group:
    SET LR6 LR12 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    DEC LR7 1 ;; {{number('LR10',63)}}
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    packed64_element:
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; ADD LR1 LR6 {{cr.M}} ; LD.MULT R0 LR1 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR7 {{cr.half}}.H ; ADD LR1 LR1 {{cr.M}} ; LD.MULT R0 LR1 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR7 {{cr.half}}.H ; INC LR6 {{k}} ; INC LR9 1 ; LD.MULT R0 LR6 {{cr.tmp}} ; BLT.S LR9 LR10 packed64_element ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR12 LR6 ; DEC LR15 1 ;;
    INC LR8 1 ; BNE LR15 CR0 packed64_group ;;
    INC LR0 1 ; DEC LR14 1 ;;
    BLT.S LR0 LR13 packed64_next ;;
    SET LR0 CR0 ; INC LR11 1 ;;
    packed64_next:
    BNE LR14 CR0 packed64_channel ;;
    HALT ;;
{% endmacro %}
{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% if n <= 255 %}
 {% if n %}INC {{r}} {{n}} ;;{% endif %}
 {% else %}
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
 {% endif %}
{% endmacro %}
{% macro pixel_output() %}
    SET LR8 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    {{number('LR4',stage)}} {{number('LR13',128)}} {{number('LR3',out0_d2)}}
    output_new_batch:
    SET LR0 CR0 ; SET LR12 CR0 ;;
    output_new_channel:
    SET LR11 LR4 ;;
    {% macro output_tile(tag,n) %}
    {% if n == 1 %}
    ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR2 {{cr.half}}.H ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR2 {{cr.half}}.H ; ADD LR6 LR6 {{cr.M}} ;;
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR2 {{cr.half}}.H ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
    {% else %}
    SET LR7 CR0 ;; DEC LR7 1 ;;
    {{number('LR10',n)}}
    output_new_element_{{tag}}:
    ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR7 {{cr.half}}.H ; ADD LR6 LR6 {{cr.M}} ;;
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR7 {{cr.half}}.H ; INC LR11 {{k}} ; DEC LR10 1 ;;
    BNE LR10 CR0 output_new_element_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full if n == 128 else cr.outtail ~ '.L'}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
    {% endif %}
    {% endmacro %}
    {% set tiles = (out0_d1 - 1) // 128 %}
    {% set last = (out0_d1 - 1) % 128 + 1 %}
    {% if tiles %}
    {{number('LR14',tiles)}}
    output_new_tile:
    {{output_tile('full',128)}}
    DEC LR14 1 ;; BNE LR14 CR0 output_new_tile ;;
    {% endif %}
    {{output_tile('tail',last)}}
    INC LR12 1 ; INC LR0 1 ;;
    BLT.S LR0 LR13 output_new_next_channel ;;
    SET LR0 CR0 ; INC LR4 1 ;;
    output_new_next_channel:
    BLT.S LR12 LR3 output_new_channel ;;
    {% if out0_d0 > 1 %}
    INC LR15 1 ;;
    {{number('LR9',out0_d0)}} {{number('LR5',out0_d1*k - channels//128)}}
    ADD LR4 LR4 LR5 ; BLT.S LR15 LR9 output_new_batch ;;
    {% endif %}
    HALT ;;
    {% if false %}
    {{number('LR11',stage)}} SET LR8 CR0 ; SET LR0 CR0 ; SET LR5 CR0 ;;
    SET LR4 CR0 ;;
    {{number('LR10',rows * k)}}
    {% if channels % 128 %}{{number('LR9',k-1)}}{% endif %}
    DEC LR10 1 ;;
    output_linear:
    ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
    {{scalar('ADD.FIRST')}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    ADD LR6 LR6 {{cr.M}} ; {{scalar('ADD')}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    {{scalar('ADD',fmt=rq)}} ;;
    {% if channels % 128 %}
    BEQ LR4 LR9 output_linear_tail ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; INC LR4 1 ; B output_linear_next ;;
    output_linear_tail:
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR4 CR0 ;;
    output_linear_next:
    {% else %}
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    {% endif %}
    INC LR11 1 ; INC LR8 1 ; INC LR5 1 ; BLT.S LR5 LR10 output_linear ;;
    HALT ;;
    {% endif %}
{% endmacro %}
{% macro scalar(op='ADD',imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro mac(slot,op='ADD',src='R0') %}
 MULT.RC.VV {{ slot }} {{ src }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro product(a,na,b,nb,dest,prefetched=false,next_a=none,reset_a=false,short_last=false) %}
 {% if not prefetched %}LD.MULT.CYCLIC {{ a }} {{ cr.tmp }} LR0 ;;{% endif %}
 SET LR1 {{ a }} ; SET LR4 {{ b }} ; SET LR8 {{ dest }} ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for i in range(na) %}{% for j in range(nb) %}
  {% if not (short_last and i == na-1 and loop.last) %}
  MULT.RC.VV LR0 R{{ j }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if nb == 2 and i == 0 and j == 0 %} ; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.tmp }}{% endif %}{% if loop.last and i + 1 < na %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %}{% if i + 1 == na and (loop.last or short_last) %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8{% if narrow and reset_a %} ; ADD LR4 LR13 CR1 ; LD.MULT R1 LR4 {{cr.epsilon}}{% endif %}{% endif %} ;;
  {% endif %}
 {% endfor %}{% endfor %}
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8{% if next_a %} ; LD.MULT.CYCLIC {{next_a}} {{cr.tmp}} LR0{% elif narrow and dest == 'LR9' %} ; ADD LR1 LR13 CR1 ; LD.MULT R1 LR1 {{cr.epsilon}}{% endif %}{% if reset_a %} ; SET LR1 {{a}}{% endif %} ;;
{% endmacro %}
{% macro newton(n) %}
 {% if n == 1 %}
 {% if not narrow %}LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ;;{% endif %}
 MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR0 ;;
 SET LR8 LR7 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR8 ;;
 {% else %}
  {{ product('LR5',n,'LR5',n,'LR7',prefetched=narrow,next_a='LR6') }}
 {% endif %}
  {{ product('LR6',2 if narrow and n == 1 else 3,'LR7',2,'LR9',true,'LR5' if not (n == 1 and narrow) else none,short_last=narrow) }}
 {% if narrow and n == 1 %}
 {# Form x * (1.5 - v*x*x/2), splitting the correction only once. #}
 MULT.VE LR3 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; SET LR1 LR9 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
 {{scalar('SUB',cr.half)}} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{scalar('SUB',cr.half)}} ; SET LR1 LR9 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
 {{mac('LR0','ADD.FIRST')}} ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{mac('LR0')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ;;
  {% else %}
  {{ product('LR5',n,'LR9',2,'LR10',true,'LR5',true) }}
 {% for i in range(n) %}
  {% if not narrow %}MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;{% endif %}
  MULT.RC.VE LR0 {{ 'LR3' if narrow else cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if narrow and loop.first %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% else %} ; SET LR1 LR10 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
 {% endif %}
  LD.MULT R0 LR5 {{ cr.tmp }} ; SET LR1 LR5 ;;
     {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% if narrow %}{% if n == 2 %} ; ADD LR4 LR3 LR3{% endif %} ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0{% endif %} ;;
{% endmacro %}
{% macro encode(reg,pieces,ds=full,prefetch_seed=false) %}
 {# Reload the quantized piece to subtract exactly what the multiplier will decode. #}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }}{% if prefetch_seed and loop.last %} ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0{% endif %} ;;
  {% endfor %}
{% endmacro %}
{% macro average(tag,staged=false) %}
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
  {% for i in range(2) %}
  LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  {% endfor %}
   {{ scalar('ADD.FIRST','CR0') }} ; SET LR4 CR0 ;;
   INC LR4 3 ;;
    {% for piece in range(1 if exact_recip else 4) %}
   LD.MULT.CYCLIC LR4 {{ cr.epsilon }} LR0 ; SET LR1 CR0 ;;
   LD.MULT R0 LR1 {{ cr.tmp }} ;;
   {% for j in range(4) %}
   MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif not exact_recip %} ; INC LR4 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
 {% endif %}
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.tmp }} ; SET LR1 LR8 ;;
 {{ scalar('ADD.FIRST',fmt=iq) }} ; ADD LR4 LR5 {{step}} ; LD.MULT R0 LR4 {{cr.tmp}} ;;
 {{ scalar('ADD',fmt=iq) }} ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% for i in range(4) %}
  {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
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
 {% if not narrow %}LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;{% endif %}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; {% if narrow %}ADD LR9 LR7 CR1{% else %}INC LR9 1{% endif %} ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
 {% endfor %}
   MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1{% if narrow and direct_mean %} ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR0{% else %} ; LD.MULT R0 LR9 {{cr.tmp}} ;; 
   {% for i in range(2) %}MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}}{% if not loop.last %} ;;{% else %} ; INC LR9 1{% endif %}{% endfor %}{% endif %}
{% endmacro %}
{% macro input_store(ds) %}
 ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR8 ;;
{% endmacro %}
{# Multiply two-piece factors using the fourth cyclic slot for the transient. #}
{% macro affine(ds,advance,prefetch=false,ready=false) %}
 {% if not prefetch %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif not ready %}SET LR10 LR11 ;;{% endif %}
 {# Multiply the hardware rsqrt by both weight pieces. #}
  {% for i in range(3) %}
      {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }}{% if loop.first %} ; LD.MULT R1 LR9 {{ cr.tmp }}{% endif %}{% if narrow and loop.last %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
     {% if not narrow and loop.first %}{{mac('LR15')}} ;;{% endif %}
    {% if not narrow or not loop.last %}{{ mac('LR4') }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;{% endif %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR3 ;;
   {% if not narrow %}
   ADD LR10 LR1 CR1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
   {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10 ;;
   {% endif %}
   {{ mac('LR3','ADD.FIRST','R1') }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
   {{ mac('LR3') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
   {% if narrow %}{{ mac('LR3') }} ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
    {{ mac('LR3') }} ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    {{ mac('LR0') }} ; DEC LR9 1 ;;
    {% else %}
    INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR3 ;;
    {{ mac('LR3') }} ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ; DEC LR9 1 ;;
    LD.MULT.CYCLIC LR10 {{cr.tmp}} LR3 ;;
    {{mac('LR3',src='R1')}} ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;;
    {% endif %}
    {{ mac('LR3',src='R1') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
    {% if not narrow %}INC LR9 1 ;;{% endif %}
  {% for i in range(3) %}
            {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.beta }}{% else %} ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR14{% if not advance %} ; INC LR2 1{% endif %}{% endif %} ;;
     {% endfor %}
     ADD LR1 LR14 {{cr.M}} ; LD.MULT R0 LR14 {{cr.tmp}} ;;
     {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
     {% if not direct_output %}LD.MULT R0 LR1 {{cr.tmp}} ;;
     {{scalar('SUB',fmt=q)}} ; ADD LR1 LR1 {{cr.M}} ;;
     ACTIVATE.QUANTIZE identity {{ds}} {{rq}} {{cr.tmp}} LR1 ;;
     {% endif %}
            INC LR14 1{% if advance %} ; INC LR11 1 {% if k <= 2 %}; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% endif %} ;;
{% endmacro %}

{% macro gathered(ds) %}
 ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR8 ;;
 LD.MULT R0 LR8 {{cr.tmp}} ;;
 {{scalar('SUB',fmt=iq)}} ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR15 ; INC LR8 1 ;;
{% endmacro %}

{# Read a contiguous packed logical row, including a row starting at lane 64. #}
{% macro packed_input() %}
 SET LR6 LR2 ; SET LR3 CR0 ; SET LR0 CR0 ;;
 {% if padded_input %}
 {{number('LR4',in0_d1)}} {{number('LR7',(in0_d1*in0_d2+127)//128)}}
 packed_input_batch:
 BLT.S LR6 LR4 packed_input_batch_done ;;
 SUB LR6 LR6 LR4 ; ADD LR3 LR3 LR7 ; B packed_input_batch ;;
 packed_input_batch_done:
 {% endif %}
 SET LR4 CR0 ;;
 {% for bit in range(channels.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD LR4 LR4 LR4 ;;{% endif %}
 {% if (channels // 2**bit) % 2 %}ADD LR4 LR4 LR6 ;;{% endif %}
 {% endfor %}
 {% for bit in range(((in0_d1*channels+127)//128).bit_length()-1,-1,-1) %}
 {{number('LR7',128*2**bit)}}
 BLT.S LR4 LR7 packed_input_bit_{{bit}} ;;
 SUB LR4 LR4 LR7 ; {{number('LR7',2**bit)}} ADD LR3 LR3 LR7 ;;
 packed_input_bit_{{bit}}:
 {% endfor %}
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
 {% if channels == 64 and in0_d2 == channels %}
 LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{tail}} {{source_q}} ; ACC.ADD.FIRST ;;
 {{gathered(tail)}}
 {% else %}
 {{number('LR9',channels)}} {{number('LR10',128)}} {{number('LR7',127)}}
 SET LR5 CR0 ;; DEC LR5 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
 packed_input_element:
 MULT.EE LR4 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; DEC LR9 1 ;;
 INC LR4 1 ; BEQ LR9 CR0 packed_input_last ;;
 BLT.S LR4 LR10 packed_input_lane ;;
 SET LR4 CR0 ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
 packed_input_lane:
 BLT.S LR5 LR7 packed_input_element ;;
 {{gathered(full)}} INC LR15 1 ; DEC LR5 128 ; LD.MULT R0 LR3 {{cr.in0}} ; B packed_input_element ;;
 packed_input_last:
 {{gathered(tail)}}
 {% endif %}
 {% endmacro %}

{% macro whole_gather() %}
 {% if channels % 2 == 0 %}
 {% set groups = (2*in0_d1+127)//128 %}
 SET LR1 LR2 ; SET LR3 CR0 ; SET LR0 CR0 ;;
 {% if in0_d0 > 1 %}
 {{number('LR7',in0_d1)}} {{number('LR9',((in0_d2+1)//2)*groups)}}
 whole_fast_batch:
 BLT.S LR1 LR7 whole_fast_batch_done ;;
 SUB LR1 LR1 LR7 ; ADD LR3 LR3 LR9 ; B whole_fast_batch ;;
 whole_fast_batch_done:
 {% endif %}
 SET LR4 LR1 ; SET LR6 LR3 ;;
 {{number('LR7',in0_d1)}} ADD LR4 LR4 LR7 ;;
 {{number('LR7',128)}}
 whole_fast_lane0:
 BLT.S LR1 LR7 whole_fast_lane0_done ;;
 DEC LR1 128 ; INC LR3 1 ; B whole_fast_lane0 ;;
 whole_fast_lane0_done:
 SET LR0 CR0 ;;
 whole_fast_lane1:
 BLT.S LR4 LR7 whole_fast_lane1_done ;;
 DEC LR4 128 ; INC LR6 1 ; B whole_fast_lane1 ;;
 whole_fast_lane1_done:
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
 {{number('LR11',groups)}} {{number('LR10',channels//2)}} {{number('LR9',127)}}
 SET LR5 CR0 ;; DEC LR5 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
 whole_fast_pair:
 MULT.EE LR1 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; ADD LR3 LR3 LR11 ; LD.MULT R0 LR6 {{cr.in0}} ;;
 MULT.EE LR4 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; ADD LR6 LR6 LR11 ; DEC LR10 1 ;;
 BEQ LR10 CR0 whole_fast_tail ;;
 LD.MULT R0 LR3 {{cr.in0}} ; BLT.S LR5 LR9 whole_fast_pair ;;
 {{gathered(full)}} INC LR15 1 ; DEC LR5 128 ; LD.MULT R0 LR3 {{cr.in0}} ; B whole_fast_pair ;;
 whole_fast_tail:
 {{gathered(tail)}}
 {% else %}
 {% set groups = (2*in0_d1+127)//128 %}
 SET LR1 LR2 ; SET LR7 CR0 ; SET LR0 CR0 ;;
 {{number('LR4',in0_d1)}}
 {% if in0_d0 > 1 %}
 {{number('LR6',((in0_d2+1)//2)*groups)}}
 whole_batch:
 BLT.S LR1 LR4 whole_batch_done ;;
 SUB LR1 LR1 LR4 ; ADD LR7 LR7 LR6 ; B whole_batch ;;
 whole_batch_done:
 {% endif %}
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
 {{number('LR10',channels)}} {{number('LR11',groups)}}
 {{number('LR13',2*in0_d1)}}
 {% if 2*in0_d1 > 128 %}{{number('LR6',256)}}{% endif %}
 SET LR5 CR0 ;; DEC LR5 1 ;;
 whole_element:
 SET LR12 LR1 ; SET LR3 LR7 ;;
 {% if 2*in0_d1 > 128 %}
 {{number('LR0',128)}} BLT.S LR12 LR0 whole_lane_done ;;
 whole_lane_block:
 DEC LR12 128 ; INC LR3 1 ; BGE.S LR12 LR6 whole_lane_block ;;
 whole_lane_done:
 SET LR0 CR0 ;;
 {% endif %}
 LD.MULT R0 LR3 {{cr.in0}} ;;
 MULT.EE LR12 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; DEC LR10 1 ; BEQ LR10 CR1 whole_tail ;;
 ADD LR1 LR1 LR4 ;;
 BLT.S LR1 LR13 whole_next ;;
 SUB LR1 LR1 LR13 ; ADD LR7 LR7 LR11 ;;
 whole_next:
 {{number('LR0',127)}} BLT.S LR5 LR0 whole_element_reset ;;
 SET LR0 CR0 ;;
 {{gathered(full)}} INC LR15 1 ; DEC LR5 128 ; B whole_element ;;
 whole_element_reset:
 SET LR0 CR0 ; B whole_element ;;
 whole_tail:
 {{gathered(tail)}}
 {% endif %}
{% endmacro %}

{# Translate view offset b*T*C + c*T + t into physical [b, token, channel].
   LR3 is the scaled physical channel; LR7 is batch base plus token block. #}
 {% macro packed_view_gather() %}
 {% set t = in0_d1 %}
 {% set c = in0_d2 %}
 {% set delta = (t % c) * t + t // c %}
 {% set wrapped = delta - t*c + 1 %}
 {# Decode the initial stored (token, channel) from the view's row index.
    A complete pack is row-aligned; within a batch the address is c*T+t. #}
 SET LR1 LR2 ; SET LR3 CR0 ; SET LR12 CR0 ;;
 {% if in0_d0 > 1 %}
  {{number('LR4',t)}} {{number('LR6',(t*c+127)//128)}}
 packed_view_batch:
 BLT.S LR1 LR4 packed_view_token ;;
 SUB LR1 LR1 LR4 ; ADD LR3 LR3 LR6 ; B packed_view_batch ;;
 {% endif %}
 packed_view_token:
 {{number('LR4',c)}}
 packed_view_decode:
 BLT.S LR1 LR4 packed_view_channel ;;
 SUB LR1 LR1 LR4 ; INC LR12 1 ; B packed_view_decode ;;
 packed_view_channel:
 SET LR9 LR1 ; SET LR7 CR0 ;;
 {% for bit in range(t.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD LR7 LR7 LR7 ;;{% endif %}
 {% if (t // 2**bit) % 2 %}ADD LR7 LR7 LR1 ;;{% endif %}
 {% endfor %}
 ADD LR12 LR12 LR7 ;;
 {% for bit in range((t*c//128).bit_length()-1,-1,-1) %}
 {{number('LR7',128*2**bit)}}
 BLT.S LR12 LR7 packed_view_bit_{{bit}} ;;
 {{number('LR6',2**bit)}}
 SUB LR12 LR12 LR7 ; ADD LR3 LR3 LR6 ;;
 packed_view_bit_{{bit}}:
 {% endfor %}
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
 {{number('LR10',channels)}}
 {{number('LR6',delta//128)}}
 {% if t%c %}{{number('LR11',-(wrapped//128))}}{% endif %}
 SET LR5 CR0 ; INC LR12 128 ; SET LR13 CR0 ;;
 INC LR13 255 ;; INC LR13 1 ; DEC LR5 1 ; LD.MULT R1 LR3 {{cr.in0}} ;;
 packed_view_element:
 MULT.EE LR12 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; DEC LR10 1 {% if t%c %}; ADD LR9 LR9 {{cr.view_step}}{% endif %} ; BEQ LR10 CR1 packed_view_tail ;;
 {% if t%c %}
 BLT.S LR9 LR4 packed_view_no_wrap ;;
 SUB LR9 LR9 LR4 ; SUB LR3 LR3 LR11 {% if wrapped%128 %}; INC LR12 {{wrapped%128}}{% endif %} ; B packed_view_lane ;;
 packed_view_no_wrap:
 {% endif %}
 ADD LR3 LR3 LR6 {% if delta%128 %}; INC LR12 {{delta%128}}{% endif %} ;;
 packed_view_lane:
 BLT.S LR12 LR13 packed_view_chunk ;;
 DEC LR12 128 ; INC LR3 1 ;;
 packed_view_chunk:
 BLT.S LR5 {{cr.view_limits}}.L packed_view_element ; LD.MULT R1 LR3 {{cr.in0}} ;;
 {{gathered(full)}}
 INC LR15 1 ; DEC LR5 128 ;;
 B packed_view_element ;;
 packed_view_tail:
 {{gathered(tail)}}
 {% endmacro %}
 {% macro gather() %}
 {% set group_rows = (2*in0_d1+127)//128 %}
 {# Decode the view's linear offset into the stored tensor before packing. #}
 SET LR7 CR0 ; SET LR1 LR2 ; SET LR9 CR0 ;;
 {{number('LR4',in0_d1)}} {{number('LR11',in0_d2)}}
 {% if in0_d0 > 1 %}
 {{number('LR13',((in0_d2+1)//2)*group_rows)}}
 view_batch:
 BLT.S LR1 LR4 view_batch_done ;;
 SUB LR1 LR1 LR4 ; ADD LR7 LR7 LR13 ; B view_batch ;;
 view_batch_done:
 {% endif %}
 view_token:
 BLT.S LR1 LR11 view_token_done ;;
 SUB LR1 LR1 LR11 ; INC LR9 1 ; B view_token ;;
 view_token_done:
 {% if in0_d2 % 2 == 0 %}
 {{number('LR13',group_rows)}}
 SET LR12 CR0 ;;
 init_pair:
 BLT.S LR1 CR1 init_done ;;
 BEQ LR1 CR1 init_odd ;;
 DEC LR1 2 ; ADD LR12 LR12 LR13 ; B init_pair ;;
 init_odd:
 SET LR1 LR4 ;;
 init_done:
 SET LR6 LR1 ; SET LR1 LR12 ;;
 {{number('LR11',(in0_d2//2)*group_rows)}}
 {% endif %}
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
 {{number('LR10',channels)}}
 SET LR5 CR0 ;;
 DEC LR5 1 ;;
 view_gather:
 {% if in0_d2 % 2 == 0 %}
 ADD LR3 LR7 LR1 ; ADD LR12 LR9 LR6 ;;
 {% else %}
 SET LR12 LR1 ; SET LR3 LR7 ;;
 {% for bit in range((in0_d2//2).bit_length()-1,-1,-1) %}
 {{number('LR13',2**(bit+1))}} {{number('LR6',group_rows*2**bit)}}
 BLT.S LR12 LR13 pair_bit_{{bit}} ;;
 SUB LR12 LR12 LR13 ; ADD LR3 LR3 LR6 ;;
 pair_bit_{{bit}}:
 {% endfor %}
 BEQ LR12 CR0 view_even ;;
 SET LR12 LR4 ;;
 view_even:
 ADD LR12 LR12 LR9 ;;
 {% endif %}
 {# Strip eight rows at a time before decoding the final three lane bits. #}
 {% if 2*in0_d1 > 1024 %}
 view_coarse:
 BLT.S LR12 {{cr.lane_blocks}}.L view_medium ;;
 SUB LR12 LR12 {{cr.lane_blocks}}.L ; INC LR3 8 ; B view_coarse ;;
 view_medium:
 {% endif %}
 {% if 2*in0_d1 > 512 %}
 BLT.S LR12 {{cr.lane_blocks}}.H view_small ;;
 SUB LR12 LR12 {{cr.lane_blocks}}.H ; INC LR3 4 ;;
 view_small:
 {% endif %}
 {{number('LR13',128)}}
 view_lane:
 BLT.S LR12 LR13 view_load ;;
 DEC LR12 128 ; INC LR3 1 ; B view_lane ;;
 view_load:
 LD.MULT R0 LR3 {{cr.in0}} ;;
 MULT.EE LR12 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; DEC LR10 1 ; BEQ LR10 CR1 view_done ;;
 {% if in0_d1 // in0_d2 %}{{number('LR13',in0_d1 // in0_d2)}} ADD LR9 LR9 LR13 ;;{% endif %}
 {% if in0_d2 % 2 == 0 %}
 ADD LR1 LR1 {{cr.pair_stride}} ;;
 {% if in0_d1 % 2 %}
 BEQ LR6 CR0 view_toggle_odd ;;
 SET LR6 CR0 ;;
 {{number('LR13',group_rows)}} ADD LR1 LR1 LR13 ; B view_check_wrap ;;
 view_toggle_odd:
 SET LR6 LR4 ;;
 view_check_wrap:
 {% endif %}
 BLT.S LR1 LR11 view_no_carry ;;
 SUB LR1 LR1 LR11 ; INC LR9 1 ;;
 view_no_carry:
 {% else %}
 {% if in0_d1 % in0_d2 %}
 {{number('LR13',in0_d1 % in0_d2)}} ADD LR1 LR1 LR13 ;;
 BLT.S LR1 LR11 view_no_carry ;;
 SUB LR1 LR1 LR11 ; INC LR9 1 ;;
 view_no_carry:
 {% endif %}
 {% endif %}
 {{number('LR13',127)}}
 BLT.S LR5 LR13 view_gather ;;
 {{gathered(full)}}
 INC LR15 1 ; DEC LR5 128 ; B view_gather ;;
 view_done:
 {{gathered(tail)}}
 {% if false %}
 {{number('LR10',128)}}
 SET LR7 CR0 ; SET LR9 LR2 ;;
 {% if in0_d0 > 1 %}
 {{number('LR4',in0_d1)}} {{number('LR1',((in0_d2+1)//2)*group_rows)}}
 packed_batch:
 BLT.S LR9 LR4 packed_token ;;
 SUB LR9 LR9 LR4 ; ADD LR7 LR7 LR1 ; B packed_batch ;;
 packed_token:
 {% endif %}
 SET LR13 LR9 ;;
 {{number('LR4',in0_d1)}}
 ADD LR13 LR13 LR4 ; SET LR11 LR7 ;;
 packed_slot0:
 BLT.S LR9 LR10 packed_slot1 ;;
 DEC LR9 128 ; INC LR7 1 ; B packed_slot0 ;;
 packed_slot1:
 BLT.S LR13 LR10 packed_ready ;;
 DEC LR13 128 ; INC LR11 1 ; B packed_slot1 ;;
 packed_ready:
 {{number('LR4',group_rows)}}
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
 {{number('LR6',channels//2)}}
 SET LR5 CR0 ;;
 DEC LR5 1 ; DEC LR10 1 ;;
 {% if channels >= 2 %}
 LD.MULT R0 LR7 {{cr.in0}} ;;
 packed_pair:
 MULT.EE LR9 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; LD.MULT R0 LR11 {{cr.in0}} ; INC LR5 1 ; ADD LR7 LR7 LR4 ;;
 MULT.EE LR13 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; ADD LR11 LR11 LR4 ; DEC LR6 1 ;;
 BEQ LR6 CR0 packed_last ;;
 BLT.S LR5 LR10 packed_next ;;
 {{gathered(full)}}
 INC LR15 1 ; DEC LR5 128 ;;
 packed_next:
 LD.MULT R0 LR7 {{cr.in0}} ; B packed_pair ;;
 packed_last:
 {% endif %}
 {% if channels % 2 %}
 {% if channels > 1 %}
 BLT.S LR5 LR10 packed_odd ;;
 {{gathered(full)}}
 INC LR15 1 ; DEC LR5 128 ;;
 packed_odd:
 {% endif %}
 LD.MULT R0 LR7 {{cr.in0}} ;;
 MULT.EE LR9 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ;;
 {% endif %}
 {{gathered(tail)}}
 {% if false %}
 {% if in0_d0 == 1 and in0_d2 % 128 == 0 %}
 {# The input view advances by in0_d1 storage elements per channel. #}
 SET LR7 CR0 ; SET LR9 LR2 ; SET LR5 CR0 ;;
 SET LR6 CR0 ;;
 {{number('LR10',128)}} {{number('LR11',channels)}}
 view_initial:
 BLT.S LR9 LR10 view_initial_done ;;
 DEC LR9 128 ; INC LR7 1 ; B view_initial ;;
 view_initial_done:
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
 {% if in0_d1 // 128 %}{{number('LR13',in0_d1 // 128)}}{% endif %}
 SET LR4 LR10 ;; DEC LR4 1 ;;
 DEC LR5 1 ;;
 view_channel:
 LD.MULT R0 LR7 {{cr.in0}} ;;
 MULT.EE LR9 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; INC LR6 1 ;;
 BEQ LR6 LR11 view_tail ;;
 {% if in0_d1 // 128 %}ADD LR7 LR7 LR13 ;;{% endif %}
 {% if in0_d1 % 128 %}
 INC LR9 {{in0_d1 % 128}} ;;
 BLT.S LR9 LR10 view_no_carry ;;
 DEC LR9 128 ; INC LR7 1 ;;
 view_no_carry:
 {% endif %}
 BLT.S LR5 LR4 view_channel ;;
 {{gathered(full)}}
 INC LR15 1 ; SET LR5 CR0 ;; DEC LR5 1 ; B view_channel ;;
 view_tail:
 {{gathered(tail)}}
 {% else %}
 SET LR5 CR0 ; SET LR6 LR2 ;;
 {% for b in range(k.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD LR5 LR5 LR5 ;;{% endif %}
 {% if (k // 2**b) % 2 %}ADD LR5 LR5 LR6 ;;{% endif %}
 {% endfor %}
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
  {% if k > 6 %}
 {{number('LR6',k-1)}} SET LR4 CR0 ;;
 input_chunks:
 LD.MULT R0 LR5 {{cr.in0}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{source_q}} ; ACC.ADD.FIRST ;;
 {{gathered(full)}}
 INC LR5 1 ; INC LR15 1 ; INC LR4 1 ;;
 BLT.S LR4 LR6 input_chunks ;;
 LD.MULT R0 LR5 {{cr.in0}} ;;
 MULT.VE LR0 CR1 0 LR0 {{tail}} {{source_q}} ; ACC.ADD.FIRST ;;
 {{gathered(tail)}}
 {% else %}
 {% for i in range(k) %}
 LD.MULT R0 LR5 {{cr.in0}} ;;
 MULT.VE LR0 CR1 0 LR0 {{tail if loop.last else full}} {{source_q}} ; ACC.ADD.FIRST ;;
 {{gathered(tail if loop.last else full)}}
 {% if not loop.last %}INC LR5 1 ; INC LR15 1 ;;{% endif %}
 {% endfor %}
 {% endif %}
 {% endif %}
 {% endif %}
 {% endif %}
 {% endmacro %}
 {% macro old_gather() %}
 {% set blocks = (in0_d1+127)//128 %}
 SET LR0 CR0 ; SET LR4 LR2 ; SET LR7 CR0 ;;
 {{number('LR1',in0_d1)}} {{number('LR6',in0_d2*blocks)}}
 {% if in0_d0 > 1 %}
 gather_batch:
 BLT.S LR4 LR1 gather_batch_done ;;
 SUB LR4 LR4 LR1 ; ADD LR7 LR7 LR6 ; B gather_batch ;;
 gather_batch_done:
 {% endif %}
 {{number('LR1',in0_d2)}} SET LR3 CR0 ; SET LR8 CR0 ;;
 gather_decode_channel:
 BLT.S LR4 LR1 gather_decode_done ;;
 SUB LR4 LR4 LR1 ; INC LR8 1 ; B gather_decode_channel ;;
 gather_decode_done:
 {% for b in range(blocks.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD LR3 LR3 LR3 ;;{% endif %}
 {% if (blocks // 2**b) % 2 %}ADD LR3 LR3 LR4 ;;{% endif %}
 {% endfor %}
 SET LR4 LR8 ; SET LR13 CR0 ;;
 INC LR13 128 ;;
 gather_decode_tile:
 BLT.S LR4 LR13 gather_tile_done ;;
 DEC LR4 128 ; INC LR7 1 ; B gather_decode_tile ;;
 gather_tile_done:
 {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}} {{number('LR9',channels)}}
 {{number('LR10',(in0_d1 % in0_d2)*blocks)}}
 {{number('LR11',in0_d1 // in0_d2)}}
 SET LR5 CR0 ; SET LR12 LR6 ;; DEC LR5 1 ; DEC LR13 1 ;;
 gather_element:
 ADD LR6 LR7 LR3 ; LD.MULT R0 LR6 {{cr.in0}} ;;
 MULT.EE LR4 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; DEC LR9 1 ; INC LR5 1 ; ADD LR3 LR3 LR10 ;;
 ADD LR4 LR4 LR11 ; BEQ LR9 CR0 gather_tail ;;
 BLT.S LR3 LR12 gather_tile ;;
 SUB LR3 LR3 LR12 ; INC LR4 1 ;;
 gather_tile:
 {% set wraps = ((in0_d1 + in0_d2 - 1)//in0_d2 + 127)//128 %}
 {% if wraps <= 32 %}
 {% for i in range(wraps) %}
 BGE.S LR13 LR4 gather_chunk ;;
 DEC LR4 128 ; INC LR7 1 ;;
 {% endfor %}
 {% else %}
 BGE.S LR13 LR4 gather_chunk ;;
 DEC LR4 128 ; INC LR7 1 ; B gather_tile ;;
 {% endif %}
 gather_chunk:
 BLT.S LR5 LR13 gather_element ;;
 {{gathered(full)}} SET LR5 CR0 ; INC LR15 1 ;; DEC LR5 1 ; B gather_element ;;
 gather_tail:
 {{gathered(tail)}}
{% endmacro %}

 {% for i in range(5) %}
 {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
 {% endfor %}
  {% if false %}
  {# Gather from channel-major storage, with batch indices inside each token. #}
   SET LR8 {{cr.input_stage}} ;;
 SET LR12 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
   {{number('LR9',rows)}} {{number('LR10',channels)}}
  {{number('LR11',128)}}
  gather_row:
  {# Decode the logical row [d0,d1] to the view's storage offset. #}
  SET LR7 LR12 ; SET LR4 CR0 ;;
  {{number('LR15',in0_d1)}}
  gather_row_decode:
  BLT.S LR7 LR15 gather_row_decoded ;;
  SUB LR7 LR7 LR15 ; INC LR4 1 ; B gather_row_decode ;;
  gather_row_decoded:
  {# Packed input: channel rows contain groups of 64 tokens, with
     batch indices occupying the lane dimension within each group. #}
  SET LR3 CR0 ;; {{number('LR15',64)}}
  SET LR2 CR0 ;;
  {% for bit in range(in0_d0.bit_length()-1,-1,-1) %}
  {% if not loop.first %}ADD LR2 LR2 LR2 ;;{% endif %}
  {% if (in0_d0 // 2**bit) % 2 %}ADD LR2 LR2 LR7 ;;{% endif %}
  {% endfor %}
  ADD LR2 LR2 LR4 ;;
  SET LR1 CR0 ;;
   SET LR7 LR2 ; SET LR1 CR0 ; SET LR4 CR0 ;;
   {% set group_stride = (64 * in0_d0 + 127) // 128 %}
   {% set channel_stride = ((in0_d1 + 63) // 64) * group_stride %}
   {{number('LR14',in0_d1)}} {{number('LR0',in0_d2)}}
   gather_initial_token:
   BLT.S LR7 LR0 gather_initial_ready ;;
   SUB LR7 LR7 LR0 ; INC LR1 1 ; B gather_initial_token ;;
   gather_initial_ready:
   SET LR2 LR7 ;;
   gather_initial_batch:
   BLT.S LR1 LR14 gather_initial_done ;;
   SUB LR1 LR1 LR14 ; INC LR4 1 ; B gather_initial_batch ;;
   gather_initial_done:
  SET LR5 CR0 ; SET LR6 CR0 ;; DEC LR5 1 ;;
  SET LR15 LR11 ;; DEC LR15 1 ;;
   gather_channel:
  {# Insert the physical batch's final row padding when it is not aligned. #}
  {% if false %}
  SET LR7 LR1 ; SET LR13 LR2 ;;
  SET LR0 CR0 ;;
  {{number('LR15',(in0_d1*in0_d2)//128)}}
  gather_batch:
  BLT.S LR7 LR15 gather_batch_ready ;;
  {% set rem = (in0_d1*in0_d2)%128 %}
  BNE LR7 LR15 gather_batch_sub ;;
  DEC LR13 {{rem}} ;;
  BLT.S LR13 CR0 gather_batch_restore ;;
  INC LR13 {{rem}} ;;
  gather_batch_sub:
  SUB LR7 LR7 LR15 ; DEC LR13 {{rem}} ; ADD LR0 LR0 LR15 ;;
  INC LR0 1 ;;
  BLT.S LR13 CR0 gather_batch_borrow ;;
  B gather_batch ;;
  gather_batch_borrow:
  DEC LR7 1 ; INC LR13 128 ; B gather_batch ;;
  gather_batch_restore:
  INC LR13 {{rem}} ;;
  gather_batch_ready:
  ADD LR7 LR7 LR0 ; SET LR0 CR0 ;;
  LD.MULT R0 LR7 {{cr.in0}} ; INC LR6 1 ;;
  {% else %}
  {# Cursor in the stored tensor: batch LR4, token LR1, channel LR2. #}
   SET LR3 LR2 ; SET LR13 LR1 ;;
   {% for bit in range(channel_stride.bit_length()-2,-1,-1) %}
   ADD LR3 LR3 LR3 ;;
   {% if (channel_stride // 2**bit) % 2 %}ADD LR3 LR3 LR2 ;;{% endif %}
  {% endfor %}
  {% if in0_d1 > 64 %}
  {{number('LR0',64)}}
  gather_decode_pack:
  BLT.S LR13 LR0 gather_decode_lane ;;
  DEC LR13 64 ; INC LR3 {{group_stride}} ; B gather_decode_pack ;;
  gather_decode_lane:
  {% endif %}
   SET LR0 LR13 ;;
   {% for bit in range(in0_d0.bit_length()-2,-1,-1) %}
   ADD LR0 LR0 LR0 ;;
   {% if (in0_d0 // 2**bit) % 2 %}ADD LR0 LR0 LR13 ;;{% endif %}
  {% endfor %}
  ADD LR13 LR0 LR4 ;;
   {% if group_stride <= 4 %}
   {% for lane_row in range(group_stride-1) %}
   BLT.S LR13 LR11 gather_read ;;
   DEC LR13 128 ; INC LR3 1 ;;
   {% endfor %}
   {% else %}
   gather_decode_row:
   BLT.S LR13 LR11 gather_read ;;
   DEC LR13 128 ; INC LR3 1 ; B gather_decode_row ;;
   {% endif %}
  gather_read:
  LD.MULT R0 LR3 {{cr.in0}} ; INC LR6 1 ; INC LR5 1 ; SET LR0 CR0 ;;
  {% endif %}
   MULT.EE LR13 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; BEQ LR6 LR10 gather_tail ;;
   {% set token_step = rows // in0_d2 %}
   {% set channel_step = rows % in0_d2 %}
   {% if token_step > 255 %}{{number('LR7',token_step)}} ADD LR1 LR1 LR7 ;;
   {% elif token_step %}INC LR1 {{token_step}} ;;{% endif %}
   {% if channel_step %}
   {{number('LR7',channel_step)}} ADD LR2 LR2 LR7 ;;
   {{number('LR7',in0_d2)}}
   BLT.S LR2 LR7 gather_wrap_token ;;
   SUB LR2 LR2 LR7 ; INC LR1 1 ;;
   {% endif %}
   gather_wrap_token:
   BLT.S LR1 LR14 gather_next_channel ;;
   SUB LR1 LR1 LR14 ; INC LR4 1 ; B gather_wrap_token ;;
   gather_next_channel:
  {% if k > 1 %}
  BLT.S LR5 LR15 gather_channel ;;
 {{input_store(full)}}
 INC LR8 1 ; SET LR5 CR0 ;; DEC LR5 1 ;;
 {% endif %}
 B gather_channel ;;
  gather_tail:
  {% if channels % 128 == 0 %}{{input_store(full)}}{% else %}
  {{input_store(tail)}}
  {% endif %}
  INC LR8 1 ; INC LR12 1 ;;
  BLT.S LR12 LR9 gather_row ;;
   {% endif %}
  {% if false %}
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
  SET LR2 CR0 ;;
   {{number('LR14',stage)}}
row_loop:
   {{number('LR14',stage)}}
   SET LR1 CR0 ;;
   {% for bit in range(k.bit_length()-1,-1,-1) %}
   {% if not loop.first %}ADD LR1 LR1 LR1 ;;{% endif %}
   {% if (k // 2**bit) % 2 %}ADD LR1 LR1 LR2 ;;{% endif %}
   {% endfor %}
    ADD LR14 LR14 LR1 ;;
   {% if true %}
   {# The pixels view is already channel-major within each physical row. #}
   SET LR3 LR1 ; SET LR0 CR0 ;;
   {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
   {% for i in range(k) %}
   LD.MULT R0 LR3 {{cr.in0}} ;;
   MULT.VE LR0 CR1 0 LR0 {{tail if loop.last else full}} {{iq}} ; ACC.ADD.FIRST ;;
   {{gathered(tail if loop.last else full)}}
   {% if not loop.last %}INC LR3 1 ; INC LR15 1 ;;{% endif %}
   {% endfor %}
   {% endif %}
 {% if false %}
 {# Decode the view's linear offset into the physical packed input layout. #}
 SET LR10 LR2 ; SET LR7 CR0 ;;
 {{number('LR11',in0_d1)}}
 input_row_decode:
 BLT.S LR10 LR11 input_row_decoded ;;
 SUB LR10 LR10 LR11 ; INC LR7 1 ; B input_row_decode ;;
 input_row_decoded:
 SET LR6 LR10 ; SET LR10 CR0 ;;
 {% for bit in range(in0_d0.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD LR10 LR10 LR10 ;;{% endif %}
 {% if (in0_d0 // 2**bit) % 2 %}ADD LR10 LR10 LR6 ;;{% endif %}
 {% endfor %}
 ADD LR10 LR10 LR7 ;;
 {# Cursor is stored channel LR10, token LR11, batch LR12. #}
 SET LR11 CR0 ; SET LR12 CR0 ;;
 {{number('LR1',in0_d1*in0_d2)}}
 input_initial_batch:
 BLT.S LR10 LR1 input_initial_token_setup ;;
 SUB LR10 LR10 LR1 ; INC LR12 1 ; B input_initial_batch ;;
 input_initial_token_setup:
 {{number('LR1',in0_d2)}}
 input_initial_token:
 BLT.S LR10 LR1 input_initial_done ;;
 SUB LR10 LR10 LR1 ; INC LR11 1 ; B input_initial_token ;;
 input_initial_done:
 {{number('LR8',input_stage)}} {{number('LR15',channels)}}
 SET LR5 CR0 ; SET LR0 CR0 ;; DEC LR5 1 ;;
 input_view_element:
 SET LR6 LR11 ; SET LR7 LR12 ; SET LR4 LR10 ;;
 SET LR3 CR0 ;;
 {% set stride = ((in0_d1+255)//256)*((in0_d0*256+127)//128) %}
 {% for bit in range(stride.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD LR3 LR3 LR3 ;;{% endif %}
 {% if (stride // 2**bit) % 2 %}ADD LR3 LR3 LR4 ;;{% endif %}
 {% endfor %}
 {% if in0_d1 > 256 %}
 {{number('LR1',256)}}
 input_view_group:
 BLT.S LR6 LR1 input_view_group_done ;;
 SUB LR6 LR6 LR1 ; INC LR3 {{(in0_d0*256+127)//128}} ; B input_view_group ;;
 input_view_group_done:
 {% endif %}
 SET LR4 CR0 ;;
 {% for bit in range(in0_d0.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD LR4 LR4 LR4 ;;{% endif %}
 {% if (in0_d0 // 2**bit) % 2 %}ADD LR4 LR4 LR6 ;;{% endif %}
 {% endfor %}
 ADD LR4 LR4 LR7 ;;
 {{number('LR1',128)}}
 {% set lane_steps = (in0_d0 * (256 if in0_d1 > 256 else in0_d1) + 127)//128 - 1 %}
 {% if lane_steps <= 32 %}
 {% for i in range(lane_steps) %}
 BLT.S LR4 LR1 input_view_load ;;
 DEC LR4 128 ; INC LR3 1 ;;
 {% endfor %}
 {% else %}
 input_view_lane:
 BLT.S LR4 LR1 input_view_load ;;
 DEC LR4 128 ; INC LR3 1 ; B input_view_lane ;;
 {% endif %}
 input_view_load:
 LD.MULT R0 LR3 {{cr.in0}} ;;
 MULT.EE LR4 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; DEC LR15 1 ;;
 BEQ LR15 CR0 input_view_last ;;
 {% set dc = rows % in0_d2 %}
 {% set dt = rows // in0_d2 %}
 {% if dc %}{{number('LR1',dc)}} ADD LR10 LR10 LR1 ; {{number('LR1',in0_d2)}}
 BLT.S LR10 LR1 input_no_channel_carry ;;
 SUB LR10 LR10 LR1 ; INC LR11 1 ;;
 input_no_channel_carry:
 {% endif %}
 {% if dt %}{{number('LR1',dt)}} ADD LR11 LR11 LR1 ;;{% endif %}
 {{number('LR1',in0_d1)}}
 input_token_wrap:
 BLT.S LR11 LR1 input_token_ready ;;
 SUB LR11 LR11 LR1 ; INC LR12 1 ; B input_token_wrap ;;
 input_token_ready:
 {{number('LR1',127)}} BLT.S LR5 LR1 input_view_element ;;
 {{input_store(full)}} INC LR8 1 ; SET LR5 CR0 ;; DEC LR5 1 ; B input_view_element ;;
 input_view_last:
  {{input_store(tail)}}
 {% endif %}
   {% if false %}
   {% if false %}
   SET LR0 CR0 ; SET LR3 CR0 ; SET LR12 LR2 ;; SET LR5 CR0 ;;
   {{number('LR6',(in0_d1+127)//128)}} {{number('LR10',channels)}}
   {% if in0_d1%128 %}{{number('LR13',128-in0_d1%128)}}{% endif %}
   {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
    {{number('LR11',128)}}
    initial_lane:
    BLT.S LR12 LR11 initial_ready ;;
   DEC LR12 128 ; INC LR3 1 ; B initial_lane ;;
   initial_ready:
    DEC LR11 1 ; DEC LR5 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
   strided_element:
   MULT.EE LR12 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; DEC LR10 1 ; BEQ LR10 CR1 strided_tail ;;
    strided_load:
    ADD LR3 LR3 LR6 ; LD.MULT R0 LR3 {{cr.in0}} ; BLT.S LR5 LR11 strided_element ;;
   {{gathered(full)}} INC LR15 1 ; DEC LR5 128 ; LD.MULT R0 LR3 {{cr.in0}} ; B strided_element ;;
   strided_tail:
   {{gathered(tail)}}
   {% else %}
   {# Decode the transposed view's flat offset into channel-lane rows. #}
   SET LR6 LR2 ; SET LR3 CR0 ;;
   {{number('LR7',out0_d1)}}
   {% for bit in range(((rows - 1) // out0_d1).bit_length() - 1, -1, -1) %}
   {{number('LR7',out0_d1 * 2**bit)}}
   BLT.S LR6 LR7 input_decode_row_bit_{{bit}} ;;
   SUB LR6 LR6 LR7 ; {{number('LR7',2**bit)}} ADD LR3 LR3 LR7 ;;
   input_decode_row_bit_{{bit}}:
   {% endfor %}
   {% for bit in range(out0_d0.bit_length()-1,-1,-1) %}
   {% if not loop.first %}ADD LR6 LR6 LR6 ;;{% endif %}
   {% endfor %}
   ADD LR10 LR3 LR6 ; SET LR0 CR0 ; SET LR5 CR0 ;; DEC LR5 1 ;;
   {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
   {{number('LR11',channels)}}
   SET LR4 LR10 ; SET LR3 CR0 ;;
   {% for bit in range((in0_d0*in0_d1-1).bit_length()-1,-1,-1) %}
   {{number('LR7',in0_d2 * 2**bit)}}
   BLT.S LR4 LR7 input_decode_bit_{{bit}} ;;
   SUB LR4 LR4 LR7 ; {{number('LR7',k * 2**bit)}} ADD LR3 LR3 LR7 ;;
   input_decode_bit_{{bit}}:
   {% endfor %}
   SET LR6 LR4 ;;
   input_decode_element:
   SET LR4 LR6 ; SET LR1 LR3 ;;
   {{number('LR7',128)}}
   BLT.S LR4 LR7 input_decode_load ;;
   DEC LR4 128 ; INC LR1 1 ;;
   input_decode_load:
   LD.MULT R0 LR1 {{cr.in0}} ;;
   MULT.EE LR4 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; DEC LR11 1 ;;
   BEQ LR11 CR0 input_decode_last ;;
   {% if rows // in0_d2 %}
   {{number('LR7',(rows // in0_d2)*k)}} ADD LR3 LR3 LR7 ;;
   {% endif %}
   {% if rows % in0_d2 %}
   {{number('LR7',rows % in0_d2)}} ADD LR6 LR6 LR7 ;;
   {{number('LR7',in0_d2)}} BLT.S LR6 LR7 input_decode_no_carry ;;
   SUB LR6 LR6 LR7 ; INC LR3 {{k}} ;;
   input_decode_no_carry:
   {% endif %}
   {{number('LR7',127)}} BLT.S LR5 LR7 input_decode_element ;;
   {{gathered(full)}} INC LR15 1 ; SET LR5 CR0 ;; DEC LR5 1 ; B input_decode_element ;;
   input_decode_last:
   {{gathered(tail)}}
   {% if false %}
   {# View strides are [1,4,H*W]: spatial = batch + 4*token. #}
   SET LR6 LR2 ; SET LR3 CR0 ;;
   {{number('LR7',out0_d1)}}
   patch_a:
   BLT.S LR6 LR7 patch_d ;;
   SUB LR6 LR6 LR7 ; INC LR3 1 ; B patch_a ;;
   patch_d:
   SET LR5 CR0 ;;
   {% for bit in range(out0_d0.bit_length()-1,-1,-1) %}
   {% if not loop.first %}ADD LR5 LR5 LR5 ;;{% endif %}
   {% if (out0_d0 // 2**bit) % 2 %}ADD LR5 LR5 LR6 ;;{% endif %}
   {% endfor %}
   ADD LR3 LR3 LR5 ; SET LR5 CR0 ;;
   {# Map the spatial coordinate to the producer's four-row packed layout. #}
   {{number('LR7',4*in0_d3)}}
   {{number('LR11',(4*in0_d3+127)//128)}}
   patch_pack_row:
   BLT.S LR3 LR7 patch_pack_lane ;;
   SUB LR3 LR3 LR7 ; ADD LR5 LR5 LR11 ; B patch_pack_row ;;
   patch_pack_lane:
   {{number('LR7',128)}}
   patch_pack_chunk:
   BLT.S LR3 LR7 patch_pack_ready ;;
   DEC LR3 128 ; INC LR5 1 ; B patch_pack_chunk ;;
   patch_pack_ready:
   SET LR0 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
   DEC LR9 1 ;;
   {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
   {{number('LR11',((in0_d2+3)//4)*((4*in0_d3+127)//128))}}
   {% if channels // 128 %}
   {{number('LR10',channels // 128)}} {{number('LR7',125)}}
   patch_full_chunk:
   LD.MULT R0 LR5 {{cr.in0}} ;;
   patch_full_channel:
   MULT.EE LR3 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR9 {{cr.half}}.H ; INC LR9 1 ; ADD LR5 LR5 LR11 ; LD.MULT R0 LR5 {{cr.in0}} ; BLT.S LR9 LR7 patch_full_channel ;;
   MULT.EE LR3 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR9 {{cr.half}}.H ; INC LR9 1 ; ADD LR5 LR5 LR11 ;;
   {{gathered(full)}} INC LR15 1 ; SET LR9 CR0 ; DEC LR10 1 ;;
   DEC LR9 1 ; BNE LR10 CR0 patch_full_chunk ;;
   {% endif %}
   {% if channels % 128 %}
   LD.MULT R0 LR5 {{cr.in0}} ;;
   {% if channels % 128 == 2 %}
   MULT.EE LR3 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR9 {{cr.half}}.H ; INC LR9 1 ; ADD LR5 LR5 LR11 ; LD.MULT R0 LR5 {{cr.in0}} ;;
    {% elif channels % 128 > 2 %}
    {% if channels % 128 <= 32 %}
    {% for i in range(channels % 128 - 1) %}
    MULT.EE LR3 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR9 {{cr.half}}.H ; INC LR9 1 ; ADD LR5 LR5 LR11 ; LD.MULT R0 LR5 {{cr.in0}} ;;
    {% endfor %}
    {% else %}
    {{number('LR7',channels % 128 - 3)}}
    patch_tail_channel:
    MULT.EE LR3 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR9 {{cr.half}}.H ; INC LR9 1 ; ADD LR5 LR5 LR11 ; LD.MULT R0 LR5 {{cr.in0}} ; BLT.S LR9 LR7 patch_tail_channel ;;
    {% endif %}
   {% endif %}
   MULT.EE LR3 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR9 {{cr.half}}.H ; INC LR9 1 ;;
   {{gathered(tail)}}
   {% endif %}
   {% endif %}
   {% endif %}
   {% if false %}
    {# Decode the transposed view's flat offset into the stored tensor,
       then address its token-lane layout. #}
    {% if false %}
    SET LR10 LR2 ; SET LR0 CR0 ; SET LR5 CR0 ;;
    {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
    {{number('LR11',channels)}} {{number('LR9',in0_d2)}}
    DEC LR5 1 ;;
    new_input_element:
    SET LR12 LR10 ; SET LR6 CR0 ;;
    {% if in0_d0 > 1 %}
    {{number('LR1',in0_d1*in0_d2)}}
    new_input_batch:
    BLT.S LR12 LR1 new_input_batch_done ;;
    SUB LR12 LR12 LR1 ; INC LR6 1 ; B new_input_batch ;;
    new_input_batch_done:
    {% endif %}
    SET LR7 CR0 ;;
    {% for bit in range((in0_d1-1).bit_length()-1,-1,-1) %}
    {{number('LR4',in0_d2 * 2**bit)}}
    BLT.S LR12 LR4 new_input_token_bit_{{bit}} ;;
    SUB LR12 LR12 LR4 ; {{number('LR4',2**bit)}} ADD LR7 LR7 LR4 ;;
    new_input_token_bit_{{bit}}:
    {% endfor %}
    {# LR12 channel, LR7 token, LR6 batch. #}
    SET LR3 CR0 ;;
    {% for bit in range(in0_d2.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD LR3 LR3 LR3 ;;{% endif %}
    {% if (in0_d2 // 2**bit) % 2 %}ADD LR3 LR3 LR6 ;;{% endif %}
    {% endfor %}
    ADD LR3 LR3 LR12 ; SET LR6 LR3 ; SET LR3 CR0 ;;
    {% set blocks = (in0_d1+127)//128 %}
    {% for bit in range(blocks.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD LR3 LR3 LR3 ;;{% endif %}
    {% if (blocks // 2**bit) % 2 %}ADD LR3 LR3 LR6 ;;{% endif %}
    {% endfor %}
    {{number('LR4',128)}}
    {% for bit in range(((in0_d1-1)//128).bit_length()-1,-1,-1) %}
    {{number('LR1',128 * 2**bit)}}
    BLT.S LR7 LR1 new_input_lane_bit_{{bit}} ;;
    SUB LR7 LR7 LR1 ; INC LR3 {{2**bit}} ;;
    new_input_lane_bit_{{bit}}:
    {% endfor %}
    LD.MULT R0 LR3 {{cr.in0}} ;;
    MULT.EE LR7 CR1 0 LR0 {{full}} {{source_q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; DEC LR11 1 ;;
    BEQ LR11 CR0 new_input_last ;;
    {{number('LR1',in0_d1)}} ADD LR10 LR10 LR1 ;;
    DEC LR4 1 ; BLT.S LR5 LR4 new_input_element ;;
    {{gathered(full)}} INC LR15 1 ; DEC LR5 128 ; B new_input_element ;;
    new_input_last:
    {{gathered(tail)}}
    {% endif %}
   {% else %}
   {# The strided gather above already staged this row. #}
   {% endif %}
   {% endif %}
   {% if false %}
    SET LR5 CR0 ; SET LR0 CR0 ;;
   {% for bit in range(k.bit_length()-1,-1,-1) %}
   {% if not loop.first %}ADD LR5 LR5 LR5 ;;{% endif %}
   {% if k // 2**bit % 2 %}ADD LR5 LR5 LR2 ;;{% endif %}
   {% endfor %}
   {{number('LR8',input_stage)}} {{number('LR15',input_stage+k)}}
   {% for i in range(k) %}
   LD.MULT R0 LR5 {{cr.in0}} ;;
   MULT.VE LR0 CR1 0 LR0 {{tail if loop.last else full}} {{source_q}} ; ACC.ADD.FIRST ;;
   {{gathered(tail if loop.last else full)}}
   {% if not loop.last %}INC LR5 1 ; INC LR15 1 ;;{% endif %}
   {% endfor %}
   {% endif %}
    {{number('LR13',k)}}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
 INC LR3 128 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9{% if direct_mean %} ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{cr.epsilon}} LR15{% endif %} ;;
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
    {% if direct_mean %}
       {# Reduce x/64 directly; keep the input resident while splitting the scalar mean. #}
       LD.MULT.CYCLIC LR2 {{cr.in0}} LR4 ; SET LR9 LR7 ; SET LR1 CR0 ;;
      MULT.RC.VE LR4 {{cr.outtail}} 0 LR0 {{tail}} {{iq}} ; AGG.SUM.FIRST LR0 {{tail}} ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR1 ;;
    {% else %}
       {{inputptr()}}
        {{scalar('ADD.FIRST','CR0')}} ; SET LR9 LR7 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
     {% if k <= unroll %}
    {# Pipeline the mean reduction's loads rather than issuing load-only words. #}
    {% for i in range(k) %}
    {% set ds = tail if loop.last else full %}
        MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ds}}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
   {% else %}
    ADD LR6 LR5 LR13 ;; DEC LR6 2 ;;
    mean_chunks:
        MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM LR0 {{full}} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ; BLT.S LR5 LR6 mean_chunks ;;
     MULT.VE LR0 CR1 0 LR0 {{tail}} {{iq}} ; AGG.SUM LR0 {{tail}} ;;
     INC LR6 1 ;;
    {% endif %}
    {# Include the residual created when gathering across input row scales. #}
    {{number('LR5',input_stage+k)}} LD.MULT R0 LR5 {{cr.tmp}} ;;
    {% if k <= unroll %}
    {% for i in range(k) %}
    MULT.VE LR0 CR1 0 LR0 {{tail if loop.last else full}} {{iq}} ; AGG.SUM LR0 {{tail if loop.last else full}}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
    {% else %}
    ADD LR6 LR5 LR13 ;; DEC LR6 2 ;;
    mean_residual_chunks:
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM LR0 {{full}} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ; BLT.S LR5 LR6 mean_residual_chunks ;;
    MULT.VE LR0 CR1 0 LR0 {{tail}} {{iq}} ; AGG.SUM LR0 {{tail}} ;;
    INC LR6 1 ;;
    {% endif %}
       {{ average('mean') }}
     SET LR1 LR8 ; SET LR5 LR2 ;;
     {{inputptr()}}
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
    {% if not direct_mean %}{{ encode('LR1',4) }}{% endif %}
   {% if k > 1 and k <= unroll %}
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
     {% for piece in range(3) %}
     {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{cr.half}}.H {{q}} {{cr.tmp}} LR1 ;;
     {% if not loop.last %}LD.MULT R0 LR1 {{cr.tmp}} ;;{% endif %}
     {% endfor %}
   MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; SET LR1 CR0 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
    {% for i in range(4) %}
   MULT.RC.VE LR15 LR0 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}}{% else %} ; ACTIVATE.QUANTIZE identity {{tail}} {{q}} {{cr.tmp}} LR9{% endif %} ;;
   {% endfor %}
   LD.MULT R0 LR9 {{cr.tmp}} ;;
     {{scalar('SUB')}} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{tail}} {{q}} {{cr.tmp}} LR9 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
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
  {% if not narrow %}{{scalar('ADD.FIRST','CR0')}} ; SET LR9 LR7 ; SET LR5 CR0 ;;{% endif %}
  {% if k > 1 %}
  {{variance(true)}} ; INC LR5 1 ;;
   {% if k > 2 and k <= unroll %}
  {% for i in range(k-1) %}
   {{variance()}} ; INC LR5 1 ;;
  {% endfor %}
   {% elif k > unroll %}
    variance_chunks:
    {{variance()}} ; INC LR5 1 ;;
    BLT.S LR5 LR13 variance_chunks ;;
  {% else %}
  {{variance()}} ;;
  {% endif %}
  {% else %}
  {{variance(true)}} ;;
  {% endif %}
    {{ average('variance') }}
   {% if narrow %}
   {# LR5/LR7/LR9/LR10 keep fixed offsets for the two Newton steps. #}
   {{ scalar() }} ; LD.MULT R0 LR0 {{cr.epsilon}} ; SET LR6 LR12 ; SET LR7 CR0 ; SET LR9 CR0 ;;
   {{ scalar() }} ; INC LR7 14 ; INC LR9 16 ; ACTIVATE.QUANTIZE rsqrt {{full}} {{q}} {{cr.tmp}} LR5 ; SET LR1 LR6 ;;
   {% else %}
   LD.MULT R0 LR0 {{ cr.epsilon }} ; SET LR1 CR0 ; SET LR7 CR0 ; SET LR6 LR12 ;;
   {{ scalar() }} ; INC LR1 12 ; INC LR7 14 ; SET LR9 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
   SET LR5 LR1 ; INC LR9 16 ; SET LR10 CR0 ;;
   INC LR10 18 ; SET LR1 LR6 ;;
   {% endif %}
   {{ encode('LR1',3,prefetch_seed=narrow) }}
     {{ newton(1) }} {{ newton(2) }}
     {% if narrow %}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR11 CR0 ; INC LR7 18 ;;
    SET LR12 LR6 ; SET LR10 CR0 ; SET LR9 LR7 ; LD.MULT R0 LR0 {{ cr.gamma }} ;;
    {% else %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR15 ;;
    SET LR1 LR5 ; ADD LR4 LR3 LR3 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
   INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR11 CR0 ; SET LR7 CR0 ;;
  INC LR7 32 ; SET LR8 CR0 ; SET LR12 CR0 ;;
  INC LR8 27 ; INC LR12 9 ; SET LR9 LR7 ;;
   SET LR5 CR0 ; SET LR6 LR13 ;;
   DEC LR6 1 ;;
   {% if k <= 2 %}SET LR10 LR11 ; LD.MULT R0 LR0 {{ cr.gamma }} ;;{% endif %}
   {% endif %}
  {% if k <= 2 %}
  {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
  {% elif k == 3 %}
  {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last) }}{% endfor %}
    {% else %}
  affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }}
 {% endif %}
  {% if false %}
  {# Logical token rows already match the consumer's channel-lane rows. #}
  {{number('LR11',stage)}} SET LR9 LR2 ; SET LR8 CR0 ; SET LR0 CR0 ;; DEC LR9 1 ;;
  {{number('LR10',out0_d1)}}
  {% if out0_d0 <= 32 %}
  {% for i in range(out0_d0 - 1) %}
  BLT.S LR9 LR10 output_decode_done ;;
  SUB LR9 LR9 LR10 ; INC LR8 1 ;;
  {% endfor %}
  {% else %}
  output_decode_batch:
  BLT.S LR9 LR10 output_decode_done ;;
  SUB LR9 LR9 LR10 ; INC LR8 1 ; B output_decode_batch ;;
  {% endif %}
  output_decode_done:
  {% for bit in range(out0_d0.bit_length()-1,-1,-1) %}
  {% if not loop.first %}ADD LR0 LR0 LR0 ;;{% endif %}
  {% if (out0_d0 // 2**bit) % 2 %}ADD LR0 LR0 LR9 ;;{% endif %}
  {% endfor %}
  ADD LR8 LR8 LR0 ; SET LR0 CR0 ;;
  {% if k > 1 %}
  SET LR9 LR8 ; SET LR8 CR0 ;;
  {% for bit in range(k.bit_length()-1,-1,-1) %}
  {% if not loop.first %}ADD LR8 LR8 LR8 ;;{% endif %}
  {% if (k // 2**bit) % 2 %}ADD LR8 LR8 LR9 ;;{% endif %}
  {% endfor %}
  {{number('LR10',stage+k)}}
  {% endif %}
  {% for chunk in range(k) %}
  ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
  {{scalar('ADD.FIRST')}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
  ADD LR6 LR6 {{cr.M}} ; {{scalar('ADD')}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
  {{scalar('ADD',fmt=rq)}} ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail if loop.last else full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  {% if not loop.last %}INC LR11 1 ; INC LR8 1 ;;{% endif %}
  {% endfor %}
  BLT.S LR2 {{cr.rows}} row_loop ;;
  {{ pixel_output() }}
  HALT ;;
  {% endif %}
  BLT.S LR2 {{cr.rows}} row_loop ;;
  {{ pixel_output() }}
  {% macro emit_group(tag,n) %}
  {{number('LR10',n)}}
  SET LR5 CR0 ;; DEC LR5 1 ;;
  pack_token_{{tag}}:
  SET LR0 CR0 ; {{number('LR9',channels)}} LD.MULT R0 LR11 {{cr.tmp}} ;;
  pack_element_{{tag}}:
  ADD LR6 LR0 LR7 ; ADD LR15 LR11 {{cr.M}} ;;
  MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; LD.MULT R1 LR15 {{cr.tmp}} ;;
  MULT.EE LR6 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR5 {{cr.half}}.H ; ADD LR15 LR15 {{cr.M}} ; LD.MULT R1 LR15 {{cr.tmp}} ;;
  MULT.EE LR6 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; INC LR0 1 ; DEC LR9 1 ;;
  BLT.S LR5 LR13 pack_partial_{{tag}} ;;
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR5 CR0 ;;
  INC LR8 1 ; DEC LR5 1 ;;
  pack_partial_{{tag}}:
  BEQ LR9 CR0 pack_token_end_{{tag}} ;;
  BLT.S LR0 LR7 pack_element_{{tag}} ;;
  SET LR0 CR0 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}} ; B pack_element_{{tag}} ;;
  pack_token_end_{{tag}}:
  INC LR11 1 ; DEC LR10 1 ;; BNE LR10 CR0 pack_token_{{tag}} ;;
  {% if n*channels % 128 %}
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.{% if n == 4 %}L{% else %}H{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  INC LR8 1 ;;
  {% endif %}
  {% for pad in range((4*channels+127)//128 - (n*channels+127)//128) %}
  ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  INC LR8 1 ;;
  {% endfor %}
  {% endmacro %}
  SET LR8 CR0 ; SET LR2 CR0 ;;
  {{number('LR11',stage)}} {{number('LR7',128)}} {{number('LR13',127)}} {{number('LR4',out0_d0)}}
  packed_output_batch_actual:
  {% if out0_d1 // 4 %}
  {{number('LR14',out0_d1 // 4)}}
  packed_output_group_actual:
  {{emit_group('full_actual',4)}}
  DEC LR14 1 ;; BNE LR14 CR0 packed_output_group_actual ;;
  {% endif %}
  {% if out0_d1 % 4 %}{{emit_group('tail_actual',out0_d1 % 4)}}{% endif %}
  DEC LR4 1 ;; BNE LR4 CR0 packed_output_batch_actual ;;
  HALT ;;
  {% if false %}
  {# Transpose normalized residual planes into the consumer's 64-token tiles. #}
  {{number('LR11',stage)}} ADD LR12 LR11 {{cr.M}} ;;
  ADD LR15 LR12 {{cr.M}} ;; ADD LR4 LR15 {{cr.M}} ;;
  SET LR5 LR4 ; SET LR6 CR0 ; ADD LR9 LR4 {{cr.M}} ;;
  output_combine_new:
  LD.MULT R0 LR11 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR12 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR15 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{full}} {{rq}} ; ACC.ADD ;;
  ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ;;
  LD.MULT R0 LR5 {{cr.tmp}} ;;
  {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{full}} {{rq}} {{cr.tmp}} LR9 ;;
  INC LR11 1 ; INC LR12 1 ; INC LR15 1 ;;
  INC LR5 1 ; INC LR6 1 ; INC LR9 1 ;; BLT.S LR6 {{cr.M}} output_combine_new ;;
  SET LR8 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
  {{number('LR13',128)}}
  output_batch_new:
  SET LR0 CR0 ;;
  {{number('LR3',out0_d2)}}
  output_channel_new:
  SET LR11 LR4 ;;
   {{number('LR14',(out0_d1+127)//128)}}
  output_tile_new:
  SET LR7 CR0 ;; DEC LR7 1 ;;
   {{number('LR10',128)}}
   {% if out0_d1 % 128 %}
  BNE LR14 CR1 output_full_tile_new ;;
   {{number('LR10',out0_d1 % 128)}}
  output_full_tile_new:
  {% endif %}
  LD.MULT R0 LR11 {{cr.tmp}} ; ADD LR6 LR11 {{cr.M}} ; ADD LR9 LR0 LR13 ;;
  output_lane_new:
  MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; LD.MULT R1 LR6 {{cr.tmp}} ; INC LR7 1 ; INC LR11 {{k}} ; DEC LR10 1 ;;
  MULT.EE LR9 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR7 {{cr.half}}.H ; LD.MULT R0 LR11 {{cr.tmp}} ; ADD LR6 LR11 {{cr.M}} ; BNE LR10 CR0 output_lane_new ;;
   {% if out0_d1 % 128 %}
  BEQ LR14 CR1 output_tail_tile_new ;;
  {% endif %}
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
   {% if out0_d1 % 128 %}
  B output_stored_tile_new ;;
  output_tail_tile_new:
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  output_stored_tile_new:
  {% endif %}
  DEC LR14 1 ;;
  INC LR8 1 ;;
  BNE LR14 CR0 output_tile_new ;;
  INC LR0 1 ; DEC LR3 1 ;;
  BLT.S LR0 LR13 output_next_channel_new ;;
  SET LR0 CR0 ; INC LR4 1 ;;
  output_next_channel_new:
  BNE LR3 CR0 output_channel_new ;;
  {% if out0_d0 > 1 %}
  {{number('LR11',out0_d1*k - out0_d2//128)}}
  ADD LR4 LR4 LR11 ; INC LR12 1 ;;
  {{number('LR11',out0_d0)}} BLT.S LR12 LR11 output_batch_new ;;
  {% endif %}
  HALT ;;
  {% endif %}
  {% if false %}
  {{number('LR11',stage)}} SET LR8 CR0 ; SET LR4 CR0 ;;
  ADD LR12 LR11 {{cr.M}} ;; ADD LR15 LR12 {{cr.M}} ;;
  output_rows:
  SET LR5 CR0 ;;
  output_chunks:
  LD.MULT R0 LR11 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR12 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR15 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{full}} {{rq}} ; ACC.ADD ; INC LR5 1 ;;
  {% if channels % 128 %}
  {{number('LR6',k)}} BEQ LR5 LR6 output_tail ;;
  {% endif %}
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; B output_next ;;
  {% if channels % 128 %}
  output_tail:
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  {% endif %}
  output_next:
  INC LR11 1 ; INC LR12 1 ; INC LR15 1 ;;
  INC LR8 1 ;;
  {{number('LR6',k)}} BLT.S LR5 LR6 output_chunks ;;
  INC LR4 1 ;; BLT.S LR4 {{cr.rows}} output_rows ;;
  HALT ;;
  {% endif %}
 {% if false %}
  {{number('LR8',stage)}} SET LR9 CR0 ; SET LR2 CR0 ;;
 {{number('LR11',rows)}} {{number('LR12',channels // 32)}} {{number('LR13',128)}} {{number('LR4',32)}}
 new_pack_row:
 SET LR5 LR12 ; SET LR6 CR0 ;;
 new_pack_group:
 SET LR7 CR0 ; ADD LR1 LR8 {{cr.M}} ; LD.MULT R0 LR8 {{cr.tmp}} ;;
 {# Prime the residual plane once; the loop reloads the next lane ahead. #}
 ADD LR3 LR6 LR13 ; LD.MULT R1 LR1 {{cr.tmp}} ;;
 new_pack_lane:
 MULT.EE LR6 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; ADD LR1 LR1 {{cr.M}} ;;
 MULT.EE LR3 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR7 {{cr.half}}.H ; LD.MULT R1 LR1 {{cr.tmp}} ;;
 MULT.EE LR3 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR7 {{cr.half}}.H ; INC LR6 1 ; INC LR7 1 ; SUB LR1 LR1 {{cr.M}} ; LD.MULT R1 LR1 {{cr.tmp}} ;;
 ADD LR3 LR6 LR13 ; BLT.S LR7 LR4 new_pack_lane ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
 INC LR9 1 ;;
 BLT.S LR6 LR13 new_pack_next ;;
 SET LR6 CR0 ; INC LR8 1 ;;
 new_pack_next:
 DEC LR5 1 ;; BNE LR5 CR0 new_pack_group ;;
 {% if channels % 128 %}INC LR8 1 ;;{% endif %}
 DEC LR11 1 ;; BNE LR11 CR0 new_pack_row ;;
 HALT ;;
 {% endif %}
  {% if false %}
   {% if false %}
   {% if false %}
   {% if out0_d1 % 16 %}
   {{number('LR10',out0_d0*((out0_d1+15)//16)*16*k)}}
   aligned_zero:
   BGE.S LR14 LR10 aligned_done ;;
   ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR14 ;; INC LR14 1 ; B aligned_zero ;;
   aligned_done:
   {% endif %}
   HALT ;;
  {% else %}
  {# Repack the padded logical rows into groups of 256 contiguous rows. #}
  {{number('LR5',stage)}} SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
  SET LR9 CR0 ;;
  {{number('LR12',channels)}} {{number('LR13',rows)}} {{number('LR3',out0_d1)}}
  MULT.VE LR0 CR0 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
  pack_row:
  SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
  pack_element_new:
  MULT.EE LR1 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR6 {{cr.half}}.H ; INC LR2 1 ;;
  INC LR1 1 ; INC LR6 1 ;;
 BNE LR6 CR13.H pack_not_full ;;
  ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
  INC LR7 1 ; SET LR6 CR0 ;;
  MULT.VE LR0 CR0 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
  pack_not_full:
  BEQ LR2 LR12 pack_row_end ;;
 BNE LR1 CR13.H pack_element_new ;;
  SET LR1 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ; B pack_element_new ;;
  pack_row_end:
  INC LR5 1 ; INC LR8 1 ; INC LR9 1 ;;
  BEQ LR8 LR13 pack_finished ;;
  BNE LR9 LR3 pack_row ;;
  pack_group_done:
  SET LR9 CR0 ; B pack_row ;;
  pack_finished:
  {% if (out0_d1 * channels) % 128 != 0 %}
  {% if (rows * channels) % 128 %}
  ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ;; INC LR7 1 ;;
  {% endif %}
  MULT.VE LR0 CR0 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
  {{number('LR10',out0_d0*((out0_d1*out0_d2+127)//128))}}
  pack_zero:
  BGE.S LR7 LR10 pack_done ;;
  ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ;; INC LR7 1 ; B pack_zero ;;
  pack_done:
  {% endif %}
  HALT ;;
  {% endif %}
  {% endif %}
  {% if false %}
  {# Repack the channel-padded results into groups of sixteen logical rows. #}
  {{number('LR5',32+5*k)}} {{number('LR11',channels)}}
  {{number('LR12',128)}} {{number('LR13',16)}}
  SET LR2 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
  SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
  pack_clear:
  MULT.VE LR0 CR0 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{cr.tmp}} ;;
  pack_element:
  MULT.EE LR6 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR9 1 ;;
  INC LR6 1 ; INC LR7 1 ;;
  BLT.S LR6 LR12 pack_source_ready ;;
  SET LR6 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
  pack_source_ready:
  BLT.S LR7 LR12 pack_row_ready ;;
  ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
  INC LR10 1 ; SET LR7 CR0 ;;
  MULT.VE LR0 CR0 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
  pack_row_ready:
  BLT.S LR9 LR11 pack_element ;;
  SET LR9 CR0 ; INC LR2 1 ; INC LR8 1 ;;
  BEQ LR6 CR0 pack_source_aligned ;;
  SET LR6 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
  pack_source_aligned:
  BEQ LR2 {{cr.M}} pack_final ;;
  BLT.S LR8 LR13 pack_element ;;
  SET LR8 CR0 ;;
  BEQ LR7 CR0 pack_clear ;;
  ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
  INC LR10 1 ; SET LR7 CR0 ; B pack_clear ;;
  pack_final:
  BEQ LR7 CR0 pack_done ;;
  ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
  INC LR10 1 ;;
  pack_done:
  {{number('LR11',out0_d0*((out0_d1+15)//16)*((16*out0_d2+127)//128))}}
  MULT.VE LR0 CR0 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
  pack_padding:
  BGE.S LR10 LR11 pack_halt ;;
  ACTIVATE.QUANTIZE identity {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
  INC LR10 1 ; B pack_padding ;;
  pack_halt:
  HALT ;;
  {% endif %}
   {% if not direct_output %}
    {% if true %}
    {{ pixel_output() }}
    {% elif false %}
    {# Transpose channel-lane residuals into groups of 64 logical rows. #}
    {{emit_packed64()}}
    {% elif false %}
   {# Emit consecutive token runs for each channel pair. The second run
     continues in the first run's partial row when the boundary is unaligned. #}
  {% macro packed_run(tag) %}
  SET LR15 LR1 ; ADD LR7 LR0 LR13 ;;
  {{number('LR10',out0_d1)}}
  LD.MULT R0 LR15 {{cr.tmp}} ; ADD LR6 LR15 {{cr.M}} ;;
  LD.MULT R1 LR6 {{cr.tmp}} ;;
  packed_segment_{{tag}}:
  ADD LR11 LR5 LR10 ;;
  BLT.S LR11 LR9 packed_run_{{tag}} ;;
  SET LR11 LR9 ;;
  packed_run_{{tag}}:
   MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; INC LR15 {{k}} ; LD.MULT R0 LR15 {{cr.tmp}} ; DEC LR10 1 ;;
   MULT.EE LR7 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR5 {{cr.half}}.H ; ADD LR6 LR6 {{cr.M}} ; LD.MULT R1 LR6 {{cr.tmp}} ;;
   MULT.EE LR7 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; SUB LR6 LR6 {{cr.M}} ;;
   INC LR6 {{k}} ; LD.MULT R1 LR6 {{cr.tmp}} ; BLT.S LR5 LR11 packed_run_{{tag}} ;;
  BLT.S LR5 LR9 packed_partial_{{tag}} ;;
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR5 CR0 ;;
  INC LR8 1 ; DEC LR5 1 ;;
  packed_partial_{{tag}}:
  BNE LR10 CR0 packed_segment_{{tag}} ;;
  INC LR0 1 ;; BLT.S LR0 LR13 packed_lane_{{tag}} ;;
  SET LR0 CR0 ; INC LR1 1 ;;
  packed_lane_{{tag}}:
  {% endmacro %}
  SET LR8 CR0 ; SET LR2 CR0 ;;
  {{number('LR4',stage)}} {{number('LR13',128)}} {{number('LR9',127)}} {{number('LR3',out0_d0)}}
  packed_output_batch:
  SET LR0 CR0 ; SET LR1 LR4 ;;
  {% if channels >= 2 %}
  {{number('LR14',channels//2)}}
  packed_output_pair:
  SET LR5 CR0 ;; DEC LR5 1 ;;
  {{packed_run('first')}}
  {{packed_run('second')}}
  {% if (2*out0_d1) % 128 %}
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  INC LR8 1 ;;
  {% endif %}
  DEC LR14 1 ;; BNE LR14 CR0 packed_output_pair ;;
  {% endif %}
  {% if channels % 2 %}
  SET LR5 CR0 ;; DEC LR5 1 ;;
  {{packed_run('odd')}}
  {% if out0_d1 % 128 %}
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  INC LR8 1 ;;
  {% endif %}
  {% set zero_rows = (2*out0_d1+127)//128 - (out0_d1+127)//128 %}
  {% if zero_rows %}
  {{number('LR10',zero_rows)}}
  MULT.EE LR0 CR0 0 LR2 {{full}} {{rq}} ; ACC.ADD.FIRST ;;
  packed_output_zero:
  ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; INC LR8 1 ; DEC LR10 1 ;;
  BNE LR10 CR0 packed_output_zero ;;
  {% endif %}
  {% endif %}
  {% if out0_d0 > 1 %}
  {{number('LR10',out0_d1*k)}}
  ADD LR4 LR4 LR10 ; DEC LR3 1 ;;
  BNE LR3 CR0 packed_output_batch ;;
  {% endif %}
  HALT ;;
    {% elif false %}
    {% macro transpose_tile(tag,n,ds) %}
 SET LR6 LR11 ; SET LR7 CR0 ; LD.MULT R0 LR11 {{cr.tmp}} ;;
 ADD LR5 LR6 {{cr.M}} ; DEC LR7 1 ; LD.MULT R1 LR5 {{cr.tmp}} ;;
  {% if n > 1 %}
 transpose_{{tag}}:
 MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; INC LR6 {{k}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
 MULT.EE LR9 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR7 {{cr.half}}.H ; INC LR5 {{k}} ; LD.MULT R1 LR5 {{cr.tmp}} ; BLT.S LR7 LR10 transpose_{{tag}} ;;
 {% endif %}
 MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; INC LR7 1 ; INC LR6 {{k}} ;;
 MULT.EE LR9 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR7 {{cr.half}}.H ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 SET LR11 LR6 ; INC LR8 1 ;;
 {% endmacro %}
  SET LR8 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
  {{number('LR4',stage)}} {{number('LR13',128)}} {{number('LR3',out0_d2)}}
  {% set tiles = (out0_d1 - 1) // 128 %}
  {% set last = (out0_d1 - 1) % 128 + 1 %}
  {% if not tiles %}{{number('LR10',last)}} DEC LR10 2 ;;{% endif %}
 transpose_batch:
 SET LR0 CR0 ; SET LR12 CR0 ;;
 transpose_channel:
 SET LR11 LR4 ;;
 ADD LR9 LR0 LR13 ;;
 {% if tiles %}
 {{number('LR14',tiles)}} SET LR10 LR13 ;; DEC LR10 2 ;;
 transpose_tile_loop:
 {{transpose_tile('full',128,full)}}
 DEC LR14 1 ;; BNE LR14 CR0 transpose_tile_loop ;;
 {% endif %}
  {% if tiles %}{{number('LR10',last)}} DEC LR10 2 ;;{% endif %}
 {{transpose_tile('tail',last,cr.outtail ~ '.L')}}
 INC LR12 1 ; INC LR0 1 ;;
 {% if k > 1 %}
 BLT.S LR0 LR13 transpose_next_channel ;;
 SET LR0 CR0 ; INC LR4 1 ;;
 transpose_next_channel:
 {% endif %}
 BLT.S LR12 LR3 transpose_channel ;;
 {% if out0_d0 > 1 %}
 INC LR15 1 ;;
 {{number('LR9',out0_d0)}}
  {{number('LR5',out0_d1*k - channels//128 if k > 1 else out0_d1*k)}}
 ADD LR4 LR4 LR5 ; BLT.S LR15 LR9 transpose_batch ;;
 {% endif %}
 HALT ;;
  {% endif %}
  {% if direct_output %}
  {% if false %}
  {{number('LR10',((-out0_d1)%16)*k)}}
  direct_pad:
  ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR14 ;;
  INC LR14 1 ; DEC LR10 1 ; BNE LR10 CR1 direct_pad ;;
  {% endif %}
  HALT ;;
  {% elif false %}
  {{number('LR11',stage)}} SET LR8 CR0 ;;
  {{number('LR4',out0_d0)}}
  aligned_batch:
  {{number('LR5',out0_d1*k)}}
  aligned_chunk:
  ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
  {{scalar('ADD.FIRST',fmt=rq)}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
  {{scalar('ADD',fmt=rq)}} ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  INC LR11 1 ; INC LR8 1 ; DEC LR5 1 ;;
  BNE LR5 CR0 aligned_chunk ;;
  {% if out0_d1 % 16 and out0_d0 > 1 %}
  {{number('LR6',((-out0_d1)%16)*k)}}
  aligned_pad:
  ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  INC LR8 1 ; DEC LR6 1 ; BNE LR6 CR1 aligned_pad ;;
  {% endif %}
  DEC LR4 1 ;;
  BNE LR4 CR0 aligned_batch ;;
  HALT ;;
     {% elif aligned_output %}
  {% if aligned_output or channels == 64 %}
  {# Reconstruct all residuals in the accumulator before the only output
     quantization. For half rows, the cyclic window starts in the zero
     padding of the first token and wraps into the second token. #}
  {% macro output_piece(fmt, first, piece=0) %}
   LD.MULT.CYCLIC LR11 {{cr.tmp}} LR3 ; ADD LR15 LR11 CR1 ;;
   MULT.RC.VE LR3 CR1 0 LR0 {{full}} {{fmt}} ; ACC.ADD{% if first %}.FIRST{% endif %} ; ADD LR11 LR11 {{cr.M}} ;;
   {% if out0_d1 % 2 %}BEQ LR9 CR1 skip_second_{{piece}} ;;{% endif %}
   LD.MULT.CYCLIC LR15 {{cr.tmp}} LR0 ;;
   MULT.RC.VE LR6 CR1 0 LR0 {{full}} {{fmt}} ; ACC.ADD ;;
   {% if out0_d1 % 2 %}skip_second_{{piece}}:{% endif %}
  {% endmacro %}
  SET LR0 CR0 ; SET LR8 CR0 ;;
  {{number('LR11',stage)}}
  {% if aligned_output %}
  ADD LR12 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
  ADD LR15 LR12 {{cr.M}} ;;
  vector_output:
  MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR12 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR15 {{cr.tmp}} ;;
  MULT.VE LR0 CR1 0 LR0 {{full}} {{rq}} ; ACC.ADD ; INC LR11 1 ; INC LR12 1 ; INC LR15 1 ;;
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
  INC LR8 1 ;;
  BGE.S LR8 {{cr.M}} vector_done ;;
  LD.MULT R0 LR11 {{cr.tmp}} ; B vector_output ;;
  vector_done:
  {% else %}
  {{number('LR3',384)}} {{number('LR6',448)}} {{number('LR4',out0_d0)}}
  half_batch:
  {{number('LR9',out0_d1)}}
  half_pair:
  {% for piece in range(3) %}
  {% if piece == 0 %}
  SET LR12 LR11 ;;
  {% endif %}
  {# Label suffixes are local to the residual piece. #}
  {{output_piece(rq if piece == 2 else q, piece == 0, piece)}}
  {% endfor %}
  {% if out0_d1 % 2 %}BEQ LR9 CR1 half_odd ;;{% endif %}
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR11 LR12 ;;
  INC LR8 1 ; INC LR11 2 ; DEC LR9 2 ;;
  BLT.S CR0 LR9 half_pair ;;
  {% if out0_d1 % 2 %}
  B half_end ;;
  half_odd:
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR11 LR12 ;;
  INC LR8 1 ; INC LR11 1 ;;
  half_end:
  {% endif %}
  DEC LR4 1 ;;
  BNE LR4 CR0 half_batch ;;
  {% endif %}
  HALT ;;
  {% else %}
    {# Walk the logical chunks in pack order and join chunks that share a
    physical row without re-quantizing the two residual pieces. #}
 {% macro store_group(tag,n,ds) %}
 {{number('LR10',n)}}
 SET LR5 CR0 ;; DEC LR5 1 ;;
 output_token_{{tag}}:
  SET LR0 CR0 ; SET LR9 LR12 ; LD.MULT R0 LR11 {{cr.tmp}} ;;
  output_element_{{tag}}:
  ADD LR6 LR0 LR7 ; ADD LR15 LR11 {{cr.M}} ;;
  MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; LD.MULT R1 LR15 {{cr.tmp}} ;;
  MULT.EE LR6 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR5 {{cr.half}}.H ; ADD LR15 LR15 {{cr.M}} ; LD.MULT R1 LR15 {{cr.tmp}} ;;
  MULT.EE LR6 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; INC LR0 1 ; DEC LR9 1 ;;
 BLT.S LR5 LR13 output_partial_{{tag}} ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR5 CR0 ;;
 INC LR8 1 ; DEC LR5 1 ;;
 output_partial_{{tag}}:
 BEQ LR9 CR0 output_token_end_{{tag}} ;;
  BLT.S LR0 LR7 output_element_{{tag}} ;;
  SET LR0 CR0 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}} ; B output_element_{{tag}} ;;
 output_token_end_{{tag}}:
 INC LR11 1 ; DEC LR10 1 ;;
 BNE LR10 CR0 output_token_{{tag}} ;;
 {% if n*channels % 128 %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 INC LR8 1 ;;
 {% endif %}
 {% set padding = 0 %}
 {% if padding %}
 {{number('LR10',padding)}}
 output_pad_{{tag}}:
 ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 INC LR8 1 ; DEC LR10 1 ; BNE LR10 CR1 output_pad_{{tag}} ;;
 {% endif %}
 {% endmacro %}
 SET LR8 CR0 ; SET LR2 CR0 ;;
 {{number('LR11',stage)}} {{number('LR12',channels)}} {{number('LR7',128)}} {{number('LR13',127)}} {{number('LR4',out0_d0)}}
 output_batch:
  {{store_group('last',out0_d1,cr.outtail ~ '.L')}}
  DEC LR4 1 ;; BNE LR4 CR0 output_batch ;;
  HALT ;;
  {% endif %}
 {% endif %}
 {% if false %}
 SET LR8 CR0 ; SET LR11 CR0 ;;
 {{number('LR11',stage)}}
 output_rows:
 ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
 {{scalar('ADD.FIRST',fmt=rq)}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
 {{scalar('ADD',fmt=rq)}} ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; INC LR11 1 ;;
 INC LR8 1 ;;
 BLT.S LR8 {{cr.M}} output_rows ;;
 HALT ;;
 {% endif %}
  {% if false %}
    {# A pack group contains 256 tokens, with batch as the fastest lane. #}
  {% macro output_group(tag,count,ds) %}
  {{number('LR10',count)}}
  SET LR5 CR0 ;; DEC LR5 1 ;;
  output_token_{{tag}}:
  SET LR6 LR11 ; SET LR9 LR4 ;;
  output_batch_{{tag}}:
  LD.MULT R0 LR6 {{cr.tmp}} ; ADD LR15 LR6 {{cr.M}} ;;
  MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; LD.MULT R0 LR15 {{cr.tmp}} ;;
  MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; ADD LR6 LR6 LR3 ; DEC LR9 1 ;;
  BLT.S LR5 LR13 output_partial_{{tag}} ;;
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR5 CR0 ;;
  INC LR8 1 ; DEC LR5 1 ;;
  output_partial_{{tag}}:
  BNE LR9 CR0 output_batch_{{tag}} ;;
  {% endmacro %}
  SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
  {{number('LR1',stage)}} {{number('LR3',out0_d1*k)}} {{number('LR4',out0_d0)}}
  {{number('LR12',out0_d2)}} {{number('LR13',127)}} {{number('LR7',128)}}
  output_channel:
  SET LR11 LR1 ;;
  {% if out0_d1 > 256 %}
  {{number('LR14',(out0_d1-1)//256)}}
  output_pack:
  {{output_group('full',256,full)}}
  DEC LR14 1 ;; BNE LR14 CR0 output_pack ;;
  {% endif %}
  {{output_group('last',(out0_d1-1)%256+1,cr.outtail ~ '.L')}}
  DEC LR12 1 ;; BEQ LR12 CR0 output_done ;;
  INC LR0 1 ;; BLT.S LR0 LR7 output_channel ;;
  SET LR0 CR0 ; INC LR1 1 ; B output_channel ;;
  output_done:
  HALT ;;
  {% elif false %}
 {% macro packed(tag,n,ds) %}
 SET LR5 CR0 ; SET LR7 CR0 ; SET LR15 LR11 ;;
 {% if out0_d0 == 1 %}
 {% if n > 1 %}{{number('LR10',n-2)}}{% endif %}
 ADD LR6 LR15 {{cr.M}} ; LD.MULT R0 LR15 {{cr.tmp}} ;;
 ADD LR7 LR6 {{cr.M}} ; ADD LR9 LR0 LR13 ; LD.MULT R1 LR6 {{cr.tmp}} ;;
 {% if n > 1 %}
 DEC LR5 1 ;;
 packed_token_{{tag}}:
 MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; INC LR15 {{k}} ; LD.MULT R0 LR15 {{cr.tmp}} ;;
 MULT.EE LR9 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR5 {{cr.half}}.H ; INC LR6 {{k}} ; LD.MULT R1 LR7 {{cr.tmp}} ;;
 MULT.EE LR9 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; INC LR7 {{k}} ; LD.MULT R1 LR6 {{cr.tmp}} ; BLT.S LR5 LR10 packed_token_{{tag}} ;;
 INC LR5 1 ;;
 {% endif %}
 MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR15 {{k}} ;;
 MULT.EE LR9 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM LR5 {{cr.half}}.H ; LD.MULT R1 LR7 {{cr.tmp}} ;;
 MULT.EE LR9 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 INC LR8 1 ; SET LR11 LR15 ;;
 {% else %}
 {{number('LR10',n)}}
 packed_token_{{tag}}:
 SET LR6 LR15 ; SET LR9 CR0 ;;
 packed_batch_{{tag}}:
 LD.MULT R0 LR6 {{cr.tmp}} ;;
 MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR7 {{cr.half}}.H ; ADD LR6 LR6 {{cr.M}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
 SUB LR6 LR6 {{cr.M}} ;;
 MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR7 {{cr.half}}.H ; ADD LR6 LR6 LR3 ; INC LR9 1 ;;
 INC LR7 1 ; BLT.S LR7 LR13 packed_no_flush_{{tag}} ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR7 CR0 ;;
 INC LR8 1 ;;
 packed_no_flush_{{tag}}:
 BLT.S LR9 LR4 packed_batch_{{tag}} ;;
 INC LR15 {{k}} ; INC LR5 1 ;;
 BLT.S LR5 LR10 packed_token_{{tag}} ;;
 {% endif %}
 {% if out0_d0 != 1 %}
 {% if n*out0_d0 % 128 %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 INC LR8 1 ;;
 {% endif %}
 SET LR11 LR15 ;;
 {% endif %}
 {% set zeros = (64*out0_d0+127)//128 - (n*out0_d0+127)//128 %}
 {% if zeros %}
 {{number('LR10',zeros)}}
 MULT.EE LR0 CR0 0 LR2 {{full}} {{rq}} ; ACC.ADD.FIRST ;;
 packed_zero_{{tag}}:
 ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 INC LR8 1 ; DEC LR10 1 ; BNE LR10 CR1 packed_zero_{{tag}} ;;
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
  {{number('LR1',stage)}} {{number('LR3',out0_d1*k)}} {{number('LR4',out0_d0)}}
  {{number('LR12',channels)}} {{number('LR13',128)}}
  {% if false %}
 packed_pair:
  SET LR5 CR0 ; SET LR11 LR1 ;;
 {% for channel in range(2) %}
 SET LR15 LR11 ; ADD LR6 LR15 {{cr.M}} ; LD.MULT R0 LR15 {{cr.tmp}} ;;
 ADD LR9 LR0 LR13 ; LD.MULT R1 LR6 {{cr.tmp}} ;;
 {{number('LR14',31)}}
 packed_pair_token_{{channel}}:
 MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR15 {{k}} ; LD.MULT R0 LR15 {{cr.tmp}} ;;
 MULT.EE LR9 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; INC LR5 1 ; INC LR6 {{k}} ; LD.MULT R1 LR6 {{cr.tmp}} ; DEC LR14 1 ;;
 BNE LR14 CR0 packed_pair_token_{{channel}} ;;
 MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ;;
 MULT.EE LR9 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; INC LR5 1 ;;
 INC LR0 1 ; DEC LR12 1 ;;
 BLT.S LR0 LR13 packed_pair_lane_{{channel}} ;;
 SET LR0 CR0 ; INC LR1 1 ;;
 packed_pair_lane_{{channel}}:
 {% endfor %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 INC LR8 1 ; BNE LR12 CR0 packed_pair ;;
 HALT ;;
  {% elif false %}
 {{number('LR14',channels//2)}}
 packed_general_pair:
  SET LR5 CR0 ;; DEC LR5 1 ;; {{number('LR9',127)}}
 {% for channel in range(2) %}
   SET LR15 LR1 ; ADD LR7 LR0 LR13 ; SET LR10 CR0 ;;
  {% for bit in range(out0_d1.bit_length()-1,-1,-1) %}
  {% if not loop.first %}ADD LR10 LR10 LR10 ;;{% endif %}
  {% if (out0_d1 // 2**bit) % 2 %}INC LR10 1 ;;{% endif %}
  {% endfor %}
   LD.MULT R0 LR15 {{cr.tmp}} ; ADD LR6 LR15 {{cr.M}} ;;
   LD.MULT R1 LR6 {{cr.tmp}} ;;
   packed_general_token_{{channel}}:
    MULT.EE LR0 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM.FIRST LR5 {{cr.half}}.H ; INC LR5 1 ; INC LR15 {{k}} ; LD.MULT R0 LR15 {{cr.tmp}} ; DEC LR10 1 ;;
    MULT.EE LR7 CR1 0 LR2 {{full}} {{rq}} ; AGG.SUM LR5 {{cr.half}}.H ; ADD LR6 LR15 {{cr.M}} ; LD.MULT R1 LR6 {{cr.tmp}} ; BLT.S LR5 LR9 packed_general_noflush_{{channel}} ;;
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR5 CR0 ;; INC LR8 1 ; DEC LR5 1 ;;
  packed_general_noflush_{{channel}}:
   BNE LR10 CR0 packed_general_token_{{channel}} ;;
  {% if out0_d1 % 128 %}
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR5 CR0 ;; INC LR8 1 ; DEC LR5 1 ;;
  {% endif %}
  INC LR0 1 ;; BLT.S LR0 LR13 packed_general_lane_{{channel}} ;;
 SET LR0 CR0 ; INC LR1 1 ;;
 packed_general_lane_{{channel}}:
 {% endfor %}
 DEC LR14 1 ;; BNE LR14 CR0 packed_general_pair ;;
 HALT ;;
 {% else %}
  packed_channel:
 SET LR11 LR1 ;;
 {% if out0_d1 > 64 %}
 {{number('LR14',(out0_d1-1)//64)}}
 packed_group:
 {{packed('full',64,cr.outtail ~ '.H')}}
 DEC LR14 1 ; BNE LR14 CR1 packed_group ;;
 {% endif %}
 {{packed('tail',(out0_d1-1)%64+1,cr.outtail ~ '.L')}}
 DEC LR12 1 ; BEQ LR12 CR1 packed_done ;;
 INC LR0 1 ;;
 BLT.S LR0 LR13 packed_channel ;;
 SET LR0 CR0 ; INC LR1 1 ; B packed_channel ;;
  packed_done:
  HALT ;;
 {% endif %}
 {% if false %}
     {% if out0_d0 == 1 and out0_d1 >= 64 and out0_d1 % 16 == 0 and channels % 8 == 0 and k == 1 %}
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
     MULT.VE LR9 CR1 0 LR9 {{full}} {{rq}} ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR4 {{k}} ; LD.MULT R0 LR4 {{cr.tmp}} ;;
      {% for token in range(14) %}
      MULT.VE LR9 CR1 0 LR9 {{full}} {{rq}} ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR4 {{k}} ; ADDBI LRD2 1 ; LD.MULT R0 LR4 {{cr.tmp}} ;;
      {% endfor %}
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
     {% elif out0_d1 >= 64 %}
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
     {% else %}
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
   {% endif %}
 {% endif %}
{% endif %}

{% if false %}
{# Pack consecutive pairs of token vectors, with zeroes past each pair. #}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro clear_tile() %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro output_tile(pass) %}
 ADD LR8 LR9 LR13 ;;
 {% if pass == 0 %}
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR8 ;;
 {% else %}
 LD.MULT R0 LR8 {{cr.tmp}} ; SET LR0 CR0 ;;
 {{scalar()}} ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{oq}} {{cr.out0}} LR9 ;;
 {% endif %}
 INC LR9 1 ; SET LR8 CR0 ;;
{% endmacro %}
{% for pass in range(2) %}
{% set p = '_' ~ pass %}
{{number('LR4',stage)}} {{number('LR15',out0_d0)}}
ADD LR13 LR4 {{cr.M}} ;; ADD LR13 LR13 {{cr.M}} ;;
{% if pass %}ADD LR4 LR4 {{cr.M}} ;;{% endif %}
{{number('LR12',out0_d1)}} {{number('LR11',128)}}
SET LR9 CR0 ; SET LR8 CR0 ;;
packed_batch{{p}}:
 {{number('LR10',out0_d2)}} SET LR7 LR4 ; SET LR6 CR0 ; SET LR14 CR0 ;;
packed_pair{{p}}:
 {{clear_tile()}}
packed_channel{{p}}:
 {% if out0_d1 == 1 %}
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 MULT.EE LR6 CR1 0 LR8 {{full}} {{q}} ; ACC.RESHAPE LRD2 LRD2 7 ; INC LR0 1 ;;
 ADDBI LRD2 1 ;;
 {% else %}
 SET LR5 LR7 ; SET LR1 LR12 ;;
 LD.MULT R0 LR5 {{cr.tmp}} ;;
packed_load{{p}}:
 MULT.EE LR6 CR1 0 LR8 {{full}} {{q}} ; ACC.RESHAPE LRD2 LRD2 7 ; INC LR5 {{k}} ; INC LR0 1 ; BNE LR0 CR13.L packed_next{{p}} ;;
 {{output_tile(pass)}}
 {{clear_tile()}}
 DEC LR1 1 ; BEQ LR1 CR1 packed_end_channel{{p}} ;;
 LD.MULT R0 LR5 {{cr.tmp}} ; B packed_load{{p}} ;;
packed_next{{p}}:
 ADDBI LRD2 1 ; DEC LR1 1 ; LD.MULT R0 LR5 {{cr.tmp}} ; BNE LR1 CR1 packed_load{{p}} ;;
packed_end_channel{{p}}:
 {% endif %}
 INC LR6 1 ; DEC LR10 1 ;;
 BNE LR6 LR11 packed_chunk_ready{{p}} ;;
 SET LR6 CR0 ; INC LR7 1 ;;
packed_chunk_ready{{p}}:
 BNE LR14 CR0 packed_pair_end{{p}} ;;
 BEQ LR10 CR0 packed_odd{{p}} ;;
 SET LR14 CR1 ; B packed_channel{{p}} ;;
packed_pair_end{{p}}:
 SET LR14 CR0 ; BEQ LR0 CR0 packed_pair_done{{p}} ;;
 {{output_tile(pass)}}
packed_pair_done{{p}}:
 BNE LR10 CR0 packed_pair{{p}} ;; B packed_batch_end{{p}} ;;
packed_odd{{p}}:
 {{number('LR1',(2*out0_d1+127)//128 - out0_d1//128)}}
packed_pad{{p}}:
 {{output_tile(pass)}}
 {{clear_tile()}}
 DEC LR1 1 ;; BNE LR1 CR0 packed_pad{{p}} ;;
packed_batch_end{{p}}:
 {{number('LR5',out0_d1*k)}} ADD LR4 LR4 LR5 ; DEC LR15 1 ;; BNE LR15 CR0 packed_batch{{p}} ;;
{% endfor %}
HALT ;;
{% endif %}
