  getter sequence : UInt64
  getter status : Int32
  getter clean_output : String?

  def initialize(@sequence : UInt64, @status : Int32, @clean_output : String? = nil)
  end
