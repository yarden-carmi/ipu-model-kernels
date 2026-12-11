{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3','LR4'] %}
{% macro at(reg,n) %}
 SET {{ reg }} CR0 ;;
 {% for i in range(0,n,255) %}INC {{ reg }} {{ [255,n-i]|min }} ;;{% endfor %}
{% endmacro %}
{% macro vec(op='ADD',first=false,imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro mac(slot,op='ADD',first=false,reg='R0') %}
 MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro save(ptr,ds=full,act='identity') %}
 ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }}
{% endmacro %}
{# Split a full-precision accumulator into a leading FP8 row and residual(s). #}
{% macro encode(ptr,pieces,ds=full) %}
 {{ save(ptr,ds) }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; INC {{ ptr }} 1 ; {{ save(ptr,ds) }} ;;
 {% endfor %}
{% endmacro %}
{% macro average() %}
 {{ save('LR0') }} ; SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ vec('SUB') }} ; {{ save('LR1') }} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR3 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR4 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
{% macro load_parts(n,count) %}
 {{ at('LR1',n) }}
 {% for slot in slots[:count] %}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }}{% if not loop.first %} ; INC LR1 1{% endif %} ;;
 {% endfor %}
{% endmacro %}

{# Both transposes use eight-lane reshapes. Scratch 52..66 holds
   [8 tokens,16 channels] per row; 36..51 holds the current view tile.
   Scratch at 128+ holds the dense backing storage of the strided view. #}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
{% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
{% macro tile_setup(label,strided=false) %}
 SET LR4 CR0 ; SET LR5 LR13 ; SET LR10 CR0 ;;
 {{ at('LR11',128) }}
{{ label }}_input_row:
 BLT.S LR5 LR11 {{ label }}_input_lane ;;
 DEC LR5 128 ; INC LR4 1 ; B {{ label }}_input_row ;;
{{ label }}_input_lane:
 SET LR0 {{ cr.lane_bytes }} ; SET LR1 {{ cr.lane_bytes }} ;;
 ADDBI LRD0 4 ;;
 SET LR0 {{ cr.lane_bytes }} ; SET LR14 {{ cr.lane_bytes }} ; SET LR15 LR1 ;;
 {% if strided %}{% for i in range(2) %}ADD LR0 LR0 LR0 ; ADD LR1 LR1 LR1 ;;{% endfor %}{% endif %}
 ADDB LRD0 LR5 ; SET LR6 CR0 ; SET LR11 CR0 ;;
 INC LR6 51 ; INC LR11 {{ 52 + channels//16 - 1 }} ;;
{% endmacro %}
{% macro tile_gather(label,flat=false,high=false) %}
{% set halfstep = flat and rows%128 %}
{% set base = cr.tmp if flat else cr.in0 %}
{{ label }}_channels:
 {% if halfstep %}SET LR0 LR14 ; SET LR1 LR15 ;; ADDB LRD0 LR5 ;;{% endif %}
 SET LR8 LR14 ; SET LR9 LR15 ; INC LR6 1 ; LD.MULT R0 LR4 {{ base }} ;;
 {% for i in range(4) %}ADD LR8 LR8 LR8 ; ADD LR9 LR9 LR9 ;;{% endfor %}
 {% for c in range(16) %}
 {% set step = (rows//128 + (1 if halfstep and (c%2 or high) and not (c%2 and high) else 0)) if flat else 8 %}
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD8 0{% if c %} ; ADDBI LRD8 1{% endif %}{% if halfstep and c %} ; ADDBI LRD0 {{ 64 if (c%2 and not high) or (not c%2 and high) else -64 }}{% endif %}{% if step %} ; INC LR4 {{ step }}{% endif %}{% if not loop.last %} ; LD.MULT R0 LR4 {{ base }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR6 ; BLT.S LR6 LR11 {{ label }}_channels{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro next_tile(label) %}
 INC LR13 32 ;;
 {{ at('LR11',4*in0_d1) }}
 BLT.S LR13 LR11 {{ label }} ;;
 SUB LR13 LR13 LR11 ;;
 INC LR13 1 ;;
{{ label }}:
{% endmacro %}

{# Convert packed storage to a dense stream before applying the strided view. #}
{{ at('LR7',127) }}
packed_tile:
 {{ tile_setup('packed',true) }}
 {{ tile_gather('packed') }}
 {% for t in range(8) %}
 SET LR4 CR0 ; SET LR0 LR14 ; SET LR1 LR15 ;;
 INC LR4 52{% if t %} ; ADDBI LRD0 {{16*t}}{% endif %} ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for g in range(channels//8) %}
 {% set dst = (t*channels//8+g)%16 %}
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD8 0{% if dst %} ; ADDBI LRD8 8{% else %} ; SET LR8 LR14 ; SET LR9 LR15{% endif %}{% if g %} ; ADDBI LRD0 {{8 if g%2 else -8}}{% endif %}{% if g%2 and not loop.last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %}{% if dst == 14 %} ; INC LR7 1{% elif dst == 15 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR7{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {{ next_tile('packed_cursor_ready') }}
 INC LR2 16 ;;
 BLT.S LR2 LR12 packed_tile ;;
 SET LR2 CR0 ; SET LR13 CR0 ;;

tile:
 {{ tile_setup('view') }}
 INC LR4 128 ;;
 {% if rows%128 %}
 {# A half-row step has two phases; choose once per tile. #}
 {{ at('LR8',64) }}
 BGE.S LR5 LR8 view_high_channels ;;
 {% endif %}
 {{ tile_gather('view',true) }}
 {% if rows%128 %}
 B view_gather_done ;;
{{ tile_gather('view_high',true,true) }}
view_gather_done:
 {% endif %}
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR11 CR0 ;;
 INC LR6 35 ; INC LR11 112 ;;
tile_token:
 SET LR4 CR0 ; SET LR0 LR14 ; SET LR1 LR15 ;;
 INC LR4 52 ; ADDB LRD0 LR5 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for chunk in range(2) %}
 {% for group in range(([128,channels-128*chunk]|min)//8) %}
 {% if loop.first %}INC LR6 1 ; SET LR8 LR14 ; SET LR9 LR15 ;;{% endif %}
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD8 0{% if not loop.first %} ; ADDBI LRD8 8{% endif %}{% if group or chunk %} ; ADDBI LRD0 {{ 8 if group%2 else -8 }}{% endif %}{% if group%2 and (not loop.last or not chunk) %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ tail if chunk else full }} {{ iq }} {{ cr.tmp }} LR6{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR5 16 ; BLT.S LR5 LR11 tile_token ;;
 SET LR7 LR2 ; SET LR3 CR0 ; SET LR14 CR0 ;;
 INC LR7 16 ; INC LR3 128 ; INC LR14 9 ;;
 SET LR4 LR3 ; SET LR15 CR0 ;;
 INC LR4 128 ; INC LR15 32 ; SET LR0 CR0 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 INC LR13 8 ;;
row_loop:

 SET LR5 CR0 ;;
 INC.MODP2 LR5 LR2 4 ;;
 INC LR5 36 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM LR0 {{ tail }} ;;
 {{ average() }}
 {{ at('LR1',27) }}{{ encode('LR1',2) }}{{ load_parts(27,2) }}
 DEC LR5 1 ; SET LR9 LR15 ;;
 {% for ds in [full,tail] %}
 LD.MULT R0 LR5 {{ cr.tmp }} ;;
 {{ vec(first=true,fmt=iq) }} ; INC LR5 1 ;;
 {% for slot in slots[:2] %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
 {% endfor %}
 {{ encode('LR9',2,ds) }}
 {% if loop.first %}INC LR9 1 ;;{% endif %}
 {% endfor %}
 SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 {% for chunk in range(2) %}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if loop.first %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}
 {{ average() }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ;;
 {{ vec() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ;;
 LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
 {% for ds in [full,tail] %}
 SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }}{% if not loop.first %} ; INC LR5 1{% endif %} ;;
 {{ mac('LR0',first=true) }} ; INC LR10 2 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
 {{ mac('LR0') }} ; SET LR1 LR14 ; {{ save('LR1') }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; INC LR1 1 ; {{ save('LR1') }} ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
 {{ mac('LR8',first=true,reg='R1') }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR8') }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
 {{ mac('LR8',reg='R1') }} ;;
 {{ mac('LR8') }} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {{ vec() }} ; INC LR10 2 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {{ vec() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if loop.first %} ; INC LR11 1{% else %} ; INC LR2 2{% endif %} ;;
 {% endfor %}
 BLT.S LR2 LR7 row_loop ;;
 BLT.S LR2 LR12 tile ;;
 HALT ;;
