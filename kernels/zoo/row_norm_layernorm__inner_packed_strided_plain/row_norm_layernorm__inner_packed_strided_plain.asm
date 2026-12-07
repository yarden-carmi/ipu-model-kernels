{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set blocks = (out0_d1 + 127) // 128 %}
{% macro ve(op='ADD', first=false, fmt=q) %}
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro mac(slot='LR0', op='ADD', first=false, reg='R0') %}
MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(ptr,fmt=q,fn='identity',ds=full,base=cr.tmp) %}
ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ fmt }} {{ base }} {{ ptr }}
{%- endmacro %}
{% macro seti(reg,n) %}
 SET {{ reg }} CR0 ;;
 {% for i in range(0,n,255) %}INC {{ reg }} {{ [255,n-i]|min }} ;;{% endfor %}
{% endmacro %}
{% macro average() %}
 {# Multiply the two-part sum by the split reciprocal of the channel count. #}
 {{ store('LR0') }} ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ; SET LR1 CR1 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 SET LR2 CR1 ;;
 {{ ve('SUB') }} ; {{ store('LR1') }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.crow }} LR4 ;;
 {{ mac(first=true) }} ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR3 ;;
 {{ mac('LR3') }} ;;
 {{ mac('LR4') }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac() }} ;;
 {{ mac('LR3') }} ;;
{% endmacro %}

SET LR0 CR0 ; SET LR6 CR0 ;;
{% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
SET LR0 CR0 ;;
{# Channels separated by a complete phase period share the same lane offset. #}
{% set rem = out0_d1 % 128 %}
{% set period = 1 if rem == 0 else (2 if rem % 64 == 0 else (4 if rem % 32 == 0 else (8 if rem % 16 == 0 else (16 if rem % 8 == 0 else 32)))) %}
{% set group_words = period * out0_d1 // 128 %}
{% set group_out = period * blocks %}
{% set oq = cr.qf_out0 ~ '.L' %}
SET LR1 CR0 ; SET LR6 CR0 ; SET LR7 LR13 ;;
DEC LR14 1 ;;
{{ seti('LR12',[channels,period]|min) }}
ADD LR15 LR15 LR13 ;;
phase:
SET LR8 LR1 ; SET LR9 LR7 ;;
phase_channel:
{{ seti('LR11',blocks) }}
align_tile:
SET LR10 CR0 ;;
INC.MODP2 LR10 LR6 4 ;;
BEQ LR10 CR0 aligned_cyclic ;;
SET LR3 {{ cr.lanes4 }} ; SET LR5 {{ cr.lanes4 }} ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
ADDB LRD2 LR6 ; SET LR10 LR6 ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD2 LRD4 4 ; INC LR10 4 ;;
BGE.S LR10 {{ cr.pitch }}.H align_first_done ; INC LR10 4 ;;
align_first:
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD2 LRD4 4 ; INC LR10 4 ; ADDBI LRD2 4 ; ADDBI LRD4 4 ; BLT.S LR10 {{ cr.pitch }}.H align_first ;;
align_first_done:
ADDBI LRD4 4 ;;
BEQ LR6 CR0 aligned_tile ;;
BEQ LR8 LR14 aligned_tile ;;
INC LR8 1 ; SET LR3 {{ cr.lanes4 }} ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
DEC LR8 1 ; SET LR10 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD2 LRD4 4 ; INC LR10 4 ;;
BGE.S LR10 LR6 aligned_tile ; INC LR10 4 ;;
align_second:
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD2 LRD4 4 ; INC LR10 4 ; ADDBI LRD2 4 ; ADDBI LRD4 4 ; BLT.S LR10 LR6 align_second ;;
B aligned_tile ;;
aligned_cyclic:
LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR10 {{ cr.pitch }}.H ;;
BEQ LR6 CR0 aligned_cyclic_compute ;;
BEQ LR8 LR14 aligned_cyclic_compute ;;
INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR10 ;;
DEC LR8 1 ;;
aligned_cyclic_compute:
MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
aligned_tile:
{% macro save_alignment(ds) %}
SUB LR2 LR9 LR13 ; {{ store('LR2',oq,ds=ds,base=cr.out0) }} ;;
LD.MULT R0 LR2 {{ cr.out0 }} ;;
{{ ve('SUB',fmt=oq) }} ; {{ store('LR9',ds=ds,base='CR0') }} ;;
{% endmacro %}
{% if rem %}
BEQ LR11 CR1 aligned_tail ;;
{% endif %}
{{ save_alignment(full) }}
{% if rem %}
B aligned_next ;;
aligned_tail:
{{ save_alignment(cr.tail ~ '.L') }}
aligned_next:
{% endif %}
INC LR8 1 ; INC LR9 1 ; DEC LR11 1 ;;
BNE LR11 CR0 align_tile ;;
{% if group_words >= blocks %}{% for i in range(0,group_words-blocks,255) %}INC LR8 {{ [255,group_words-blocks-i]|min }} ;;{% endfor %}{% else %}DEC LR8 {{ blocks-group_words }} ;;{% endif %}
{% for i in range(0,group_out-blocks,255) %}INC LR9 {{ [255,group_out-blocks-i]|min }} ;;{% endfor %}
BLT.S LR9 LR15 phase_channel ;;
ADD LR1 LR1 {{ cr.stride }}.L ; ADD LR7 LR7 {{ cr.pitch }}.L ; DEC LR12 1 ;;
{% if rem %}
ADD LR10 LR6 {{ cr.stride }}.H ;;
INC.MODP2 LR6 {{ cr.stride }}.H 7 ;;
BLT.S LR10 {{ cr.pitch }}.H phase_next ;;
INC LR1 1 ;;
phase_next:
{% endif %}
BNE LR12 CR0 phase ;;
SET LR6 CR0 ;;
{{ seti('LR15',8+2*channels) }}

{% macro tile(tag,ds) %}
ADD LR11 LR6 LR13 ; SET LR8 CR0 ;;
INC LR8 8 ;;
{{ seti('LR9',channels) }}
gather_channel_{{ tag }}:
SUB LR2 LR11 LR13 ; LD.MULT R0 LR2 {{ cr.out0 }} ;;
{{ ve(first=true,fmt=oq) }} ; LD.MULT R0 LR11 CR0 ;;
{{ ve() }} ; {{ store('LR8',ds=ds) }} ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
{{ ve('SUB') }} ; INC LR8 1 ; {{ store('LR8',ds=ds) }} ;;
INC LR8 1 ; DEC LR9 1 ; ADD LR11 LR11 {{ cr.pitch }}.L ;;
BNE LR9 CR0 gather_channel_{{ tag }} ;;

{# Mean across channels, independently in all 128 lanes. #}
SET LR8 CR0 ; SET LR3 {{ cr.pitch }}.H ;;
INC LR8 8 ; ADD LR4 LR3 LR3 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
SUB LR5 LR15 CR1 ;;
{{ ve(first=true) }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
{% if channels > 1 %}
sum_{{ tag }}:
{{ ve() }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
BLT.S LR8 LR5 sum_{{ tag }} ;;
{% endif %}
{{ ve() }} ;;
{{ average() }}
{{ store('LR0') }} ; SET LR1 CR1 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ ve('SUB') }} ; {{ store('LR1') }} ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;

{# Center in FP32, retaining a residual for the variance and affine pass. #}
{{ seti('LR8',8) }}
center_{{ tag }}:
LD.MULT R0 LR8 {{ cr.tmp }} ;;
{{ ve(first=true) }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
{{ ve() }} ; DEC LR8 1 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; {{ store('LR8') }} ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
INC LR8 1 ;;
{{ ve('SUB') }} ; {{ store('LR8') }} ;;
INC LR8 1 ;;
BLT.S LR8 LR15 center_{{ tag }} ;;

{{ seti('LR8',8) }}
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
variance_{{ tag }}:
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
{{ mac() }} ;;
{{ mac() }} ;;
MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR8 1 ;;
BLT.S LR8 LR15 variance_{{ tag }} ;;
{{ average() }}
{{ seti('LR2',3) }}
LD.MULT R0 LR2 {{ cr.crow }} ;;
{{ ve() }} ; {{ store('LR0',fn='rsqrt',ds=ds) }} ;;
SET LR1 CR1 ;;
{{ store('LR1',ds=ds) }} ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ ve('SUB') }} ; INC LR1 1 ; {{ store('LR1',ds=ds) }} ;;
{# Newton factor: 1 + (1 - variance * seed^2)/2. #}
MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; {{ store('LR0',ds=ds) }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ; DEC LR1 1 ;;
{{ ve('SUB') }} ; {{ store('LR2',ds=ds) }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
{{ seti('LR11',384) }}
{{ seti('LR1',4) }}
LD.MULT R0 LR1 {{ cr.crow }} ;;
{# Start from one (1.5 - 0.5). Keep the small Newton correction separate. #}
{{ ve(first=true) }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
{{ ve('SUB') }} ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ mac('LR3',op='SUB') }} ;;
{{ mac('LR4',op='SUB') }} ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
{{ mac('LR3',op='SUB') }} ;;
{{ mac('LR4',op='SUB') }} ; {{ store('LR0',ds=ds) }} ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR4 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ mac('LR4',first=true) }} ; {{ store('LR0',ds=ds) }} ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ mac(first=true) }} ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; {{ store('LR0',ds=ds) }} ;;
LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
{{ ve('SUB') }} ; {{ store('LR1',ds=ds) }} ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;

{# Apply the split inverse standard deviation, then split gamma and beta. #}
SET LR8 CR0 ; SET LR10 LR6 ; SET LR5 LR15 ;;
DEC LR5 8 ;;
affine_{{ tag }}:
INC LR8 8 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
{{ mac(first=true) }} ;;
{{ mac('LR11') }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
{{ mac() }} ;;
{{ mac('LR11') }} ; {{ store('LR0') }} ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ ve('SUB') }} ; SET LR2 CR1 ; {{ store('LR2') }} ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR4 ;;
DEC LR8 9 ; LD.MULT R0 LR8 {{ cr.gamma }} ;;
{{ mac('LR3',first=true) }} ;;
{{ mac('LR4') }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.gamma }} ;;
{{ mac('LR3') }} ;;
{{ mac('LR4') }} ; DEC LR8 1 ; LD.MULT R0 LR8 {{ cr.beta }} ;;
{{ ve() }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.beta }} ;;
{{ ve() }} ; {{ store('LR10',cr.qf_out0 ~ '.L',act_out0|default('identity'),ds,cr.out0) }} ;;
INC LR8 1 ; ADD LR10 LR10 {{ cr.pitch }}.L ;;
BLT.S LR8 LR5 affine_{{ tag }} ;;
{% endmacro %}
{% if out0_d1 >= 128 %}
{{ seti('LR7',out0_d1 // 128) }}
full_tiles:
{{ tile('full',full) }}
INC LR6 1 ;;
BLT.S LR6 LR7 full_tiles ;;
{% endif %}
{% if out0_d1 % 128 %}
{{ tile('tail',cr.tail ~ '.L') }}
{% endif %}
HALT ;;
